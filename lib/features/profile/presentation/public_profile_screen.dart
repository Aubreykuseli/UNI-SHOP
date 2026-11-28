import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/app_config.dart';
import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/ui/state_message.dart';
import '../../../core/ui/verified_badge.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/data/models.dart';
import '../../auth/data/profile_repository.dart';
import '../../auth/presentation/auth_helpers.dart';
import '../../auth/presentation/registration/user_avatar.dart';
import '../../chat/chat_repository.dart';
import '../../home/data/listings_repository.dart';
import '../../home/presentation/listing_grid.dart';
import '../../listings/report_sheet.dart';
import 'edit_profile_screen.dart';

enum _Tab { listings, reviews, recommendations }

/// Anyone's public page: cover and avatar, badge, bio, university, rating, recommendations, and
/// tabs for active listings, reviews and who recommends them.
class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({super.key, required this.userId});
  final String userId;

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  final _profiles = locator<ProfileRepository>();
  final _listings = locator<ListingsRepository>();
  final _scroll = ScrollController();
  late final ListingFeedController _feed = ListingFeedController((after) => _listings.search(const ListingFilters(), after: after, owner: widget.userId));

  PublicProfile? _p;
  bool _loading = true;
  bool _error = false;
  bool _busyRecommend = false;
  _Tab _tab = _Tab.listings;

  final List<ReviewItem> _reviews = [];
  bool _reviewsLoaded = false;
  bool _reviewsMore = false;
  final List<Recommender> _recs = [];
  bool _recsLoaded = false;
  bool _recsMore = false;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _load();
    _feed.refresh();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 500) _more();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _feed.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final p = await _profiles.publicProfile(widget.userId);
      if (!mounted) return;
      setState(() {
        _p = p;
        _loading = false;
      });
    } catch (e, st) {
      reportError(e, st, where: 'public_profile');
      if (mounted) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  Future<void> _selectTab(_Tab t) async {
    Haptic.tap();
    setState(() => _tab = t);
    if (t == _Tab.reviews && !_reviewsLoaded) {
      final page = await _listings.reviews(widget.userId, limit: 10).catchError((_) => <ReviewItem>[]);
      if (mounted) {
        setState(() {
          _reviews.addAll(page);
          _reviewsLoaded = true;
          _reviewsMore = page.length >= 10;
        });
      }
    }
    if (t == _Tab.recommendations && !_recsLoaded) {
      final page = await _profiles.recommenders(widget.userId).catchError((_) => <Recommender>[]);
      if (mounted) {
        setState(() {
          _recs.addAll(page);
          _recsLoaded = true;
          _recsMore = page.length >= 20;
        });
      }
    }
  }

  Future<void> _more() async {
    if (_loadingMore) return;
    switch (_tab) {
      case _Tab.listings:
        _feed.loadMore();
      case _Tab.reviews:
        if (!_reviewsMore || _reviews.isEmpty) return;
        _loadingMore = true;
        try {
          final page = await _listings.reviews(widget.userId, after: _reviews.last.createdAt, limit: 10);
          if (mounted) setState(() {
            _reviews.addAll(page);
            _reviewsMore = page.length >= 10;
          });
        } catch (_) {} finally {
          _loadingMore = false;
        }
      case _Tab.recommendations:
        if (!_recsMore || _recs.isEmpty) return;
        _loadingMore = true;
        try {
          final page = await _profiles.recommenders(widget.userId, after: _recs.last.createdAt);
          if (mounted) setState(() {
            _recs.addAll(page);
            _recsMore = page.length >= 20;
          });
        } catch (_) {} finally {
          _loadingMore = false;
        }
    }
  }

  Future<void> _toggleRecommend() async {
    if (!await requireAuth(context, reason: 'Create an account to recommend people.')) return;
    final p = _p!;
    setState(() => _busyRecommend = true);
    try {
      await _profiles.setRecommend(p.id, !p.iRecommend);
      Haptic.success();
      await _load();
      if (_recsLoaded) {
        _recs.clear();
        _recsLoaded = false;
        if (_tab == _Tab.recommendations) await _selectTab(_Tab.recommendations);
      }
    } catch (e, st) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
      reportError(e, st, where: 'recommend');
    } finally {
      if (mounted) setState(() => _busyRecommend = false);
    }
  }

  Future<void> _toggleBlock() async {
    if (!await requireAuth(context, reason: 'Create an account to block people.')) return;
    final p = _p!;
    try {
      final chat = locator<ChatRepository>();
      p.iBlocked ? await chat.unblock(p.id) : await chat.block(p.id);
      await _load();
      if (mounted) showAppSnack(context, p.iBlocked ? '${p.name} is unblocked.' : '${p.name} is blocked.');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final profile = _p;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
        actions: profile == null
            ? null
            : [
                IconButton(
                  tooltip: 'Share profile',
                  onPressed: () => Share.share('${profile.name} on UNI-SHOP: ${AppConfig.profileBaseUrl}/${profile.id}'),
                  icon: AppIcon(AppIcons.share, color: p.ink),
                ),
                if (!profile.isMe)
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    icon: AppIcon(AppIcons.more, color: p.ink),
                    onSelected: (v) {
                      if (v == 'block') _toggleBlock();
                      if (v == 'report') showReportSheet(context, targetType: 'user', targetId: profile.id, title: 'Report ${profile.name}');
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'block', child: Text(profile.iBlocked ? 'Unblock' : 'Block')),
                      const PopupMenuItem(value: 'report', child: Text('Report')),
                    ],
                  ),
              ],
      ),
      body: _loading
          ? const _ProfileSkeleton()
          : _error
              ? StateMessage(icon: AppIcons.wifiOff, title: 'Could not load this profile', message: 'Check your connection and try again.', actionLabel: 'Try again', onAction: _load)
              : profile == null
                  ? const StateMessage(icon: AppIcons.user, title: 'Profile not available', message: 'This person may have left UNI-SHOP or not finished setting up.')
                  : RefreshIndicator(
                      onRefresh: () async {
                        Haptic.tap();
                        await _load();
                        await _feed.refresh();
                      },
                      child: ListenableBuilder(
                        listenable: _feed,
                        builder: (context, _) => CustomScrollView(
                          controller: _scroll,
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            SliverToBoxAdapter(child: _Header(profile: profile, busy: _busyRecommend, onRecommend: _toggleRecommend, onEdit: () async {
                              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EditProfileScreen()));
                              _load();
                            })),
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.lg),
                                child: Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
                                  _TabPill(label: 'Listings (${formatCount(profile.listingCount)})', selected: _tab == _Tab.listings, onTap: () => _selectTab(_Tab.listings)),
                                  _TabPill(label: 'Reviews (${formatCount(profile.ratingCount)})', selected: _tab == _Tab.reviews, onTap: () => _selectTab(_Tab.reviews)),
                                  _TabPill(label: 'Recommended by (${formatCount(profile.recommendCount)})', selected: _tab == _Tab.recommendations, onTap: () => _selectTab(_Tab.recommendations)),
                                ]),
                              ),
                            ),
                            ..._content(profile),
                            const SliverToBoxAdapter(child: SizedBox(height: Space.xxl)),
                          ],
                        ),
                      ),
                    ),
    );
  }

  List<Widget> _content(PublicProfile profile) {
    switch (_tab) {
      case _Tab.listings:
        return [
          ListingSlivers(
            feed: _feed,
            emptyTitle: 'No active listings',
            emptyMessage: profile.isMe ? 'Post something from the Post tab.' : 'This person has nothing for sale right now.',
          ),
        ];
      case _Tab.reviews:
        if (!_reviewsLoaded) return [const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(Space.xl), child: Center(child: CircularProgressIndicator(strokeWidth: 2.6))))];
        if (_reviews.isEmpty) return [const SliverFillRemaining(hasScrollBody: false, child: StateMessage(icon: AppIcons.star, title: 'No reviews yet', message: 'Reviews from people who chatted with this seller show up here.'))];
        return [
          SliverList.builder(
            itemCount: _reviews.length,
            itemBuilder: (context, i) {
              final r = _reviews[i];
              final p = context.palette;
              return Container(
                margin: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
                padding: const EdgeInsets.all(Space.md),
                decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  InkWell(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PublicProfileScreen(userId: r.reviewerId))),
                    child: Row(children: [
                      Flexible(child: Text(r.name, overflow: TextOverflow.ellipsis, style: context.text.titleMedium)),
                      const SizedBox(width: Space.sm),
                      VerifiedBadge(verified: r.verified, compact: true),
                      const Spacer(),
                      Text(timeAgo(r.createdAt), style: context.text.bodySmall),
                    ]),
                  ),
                  Row(children: [for (var s = 1; s <= 5; s++) AppIcon(AppIcons.star, size: 16, color: s <= r.rating ? Brand.orange : p.border, filled: s <= r.rating)]),
                  if ((r.comment ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: Space.sm), child: Text(r.comment!, style: context.text.bodyMedium)),
                ]),
              );
            },
          ),
        ];
      case _Tab.recommendations:
        if (!_recsLoaded) return [const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(Space.xl), child: Center(child: CircularProgressIndicator(strokeWidth: 2.6))))];
        if (_recs.isEmpty) return [const SliverFillRemaining(hasScrollBody: false, child: StateMessage(icon: AppIcons.heart, title: 'No recommendations yet', message: 'People who have chatted with this person can recommend them.'))];
        return [
          SliverList.builder(
            itemCount: _recs.length,
            itemBuilder: (context, i) {
              final r = _recs[i];
              return ListTile(
                leading: UserAvatar(name: r.name, path: r.avatarPath, size: 44),
                title: Row(children: [Flexible(child: Text(r.name, overflow: TextOverflow.ellipsis, style: context.text.titleMedium)), const SizedBox(width: Space.sm), VerifiedBadge(verified: r.verified, compact: true)]),
                subtitle: Text(r.username == null ? timeAgo(r.createdAt) : '@${r.username}  ·  ${timeAgo(r.createdAt)}', style: context.text.bodySmall),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PublicProfileScreen(userId: r.userId))),
              );
            },
          ),
        ];
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.profile, required this.busy, required this.onRecommend, required this.onEdit});
  final PublicProfile profile;
  final bool busy;
  final VoidCallback onRecommend;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final repo = locator<ProfileRepository>();
    final cover = repo.avatarUrl(profile.coverPath);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Stack(clipBehavior: Clip.none, children: [
        AspectRatio(
          aspectRatio: 2.6,
          child: cover == null
              ? Container(color: p.surfaceAlt)
              : CachedNetworkImage(imageUrl: cover, fit: BoxFit.cover, placeholder: (_, __) => Container(color: p.surfaceAlt), errorWidget: (_, __, ___) => Container(color: p.surfaceAlt)),
        ),
        Positioned(
          left: Space.lg,
          bottom: -40,
          child: Container(
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.bg, width: 4)),
            child: UserAvatar(name: profile.name, path: profile.avatarPath, size: 88),
          ),
        ),
      ]),
      const SizedBox(height: 48),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(profile.name, style: context.text.headlineMedium),
          if (profile.username != null) Text('@${profile.username}', style: context.text.bodyMedium?.copyWith(color: p.muted)),
          const SizedBox(height: Space.sm),
          VerifiedBadge(verified: profile.verified),
          if ((profile.bio ?? '').isNotEmpty) ...[const SizedBox(height: Space.md), Text(profile.bio!, style: context.text.bodyLarge)],
          const SizedBox(height: Space.md),
          if (profile.college != null) _Info(AppIcons.cap, profile.college!),
          if (profile.campus != null) _Info(AppIcons.mapPin, profile.campus!),
          if (profile.joined != null) _Info(AppIcons.clock, 'Joined ${shortDate(profile.joined!)}'),
          const SizedBox(height: Space.md),
          Row(children: [
            _Stat(value: profile.ratingCount == 0 ? '-' : profile.ratingAvg.toStringAsFixed(1), label: 'Rating'),
            _Stat(value: formatCount(profile.recommendCount), label: 'Recommended'),
            _Stat(value: formatCount(profile.listingCount), label: 'Listings'),
          ]),
          const SizedBox(height: Space.lg),
          if (profile.isMe)
            AppButton(label: 'Edit profile', variant: AppButtonVariant.outlined, onPressed: onEdit)
          else if (profile.canRecommend || profile.iRecommend)
            AppButton(
              label: profile.iRecommend ? 'Recommended. Tap to undo' : 'Recommend',
              variant: profile.iRecommend ? AppButtonVariant.outlined : AppButtonVariant.primary,
              loading: busy,
              leading: AppIcon(AppIcons.heart, size: 18, color: profile.iRecommend ? p.ink : p.onAccent, filled: profile.iRecommend),
              onPressed: onRecommend,
            )
          else
            Text(
              profile.allowRecommendations ? 'Chat with this person first, then you can recommend them.' : 'This person has turned recommendations off.',
              style: context.text.bodySmall,
            ),
        ]),
      ),
      const SizedBox(height: Space.lg),
    ]);
  }
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.text);
  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Row(children: [AppIcon(icon, size: 18, color: context.palette.muted), const SizedBox(width: Space.md), Expanded(child: Text(text, style: context.text.bodyMedium))]),
      );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          label: '$label: $value',
          child: Column(children: [Text(value, style: context.text.headlineSmall), Text(label, style: context.text.bodySmall)]),
        ),
      );
}

class _TabPill extends StatelessWidget {
  const _TabPill({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rSm,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          decoration: BoxDecoration(borderRadius: Radii.rSm, color: selected ? p.primary : Colors.transparent, border: Border.all(color: selected ? p.primary : p.border)),
          child: Text(label, style: context.text.labelMedium?.copyWith(color: selected ? p.onPrimary : p.ink)),
        ),
      ),
    );
  }
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) => ListView(children: const [
        AspectRatio(aspectRatio: 2.6, child: Skeleton(radius: 0)),
        Padding(padding: EdgeInsets.all(Space.lg), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(height: 40), Skeleton(height: 28, width: 220), SizedBox(height: Space.md), Skeleton(height: 18, width: 140), SizedBox(height: Space.xl), Skeleton(height: 80)])),
      ]);
}
