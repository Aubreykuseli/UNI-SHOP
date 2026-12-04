import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../../core/ui/web_back.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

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
import '../../chat/chat_screen.dart';
import '../../home/data/listings_repository.dart';
import '../../home/presentation/listing_grid.dart';
import '../../listings/report_sheet.dart';
import 'edit_profile_screen.dart';
import '../../../core/ui/app_scaffold.dart';
import '../../../core/realtime/topic_bus.dart';
import '../../../core/ui/net_image.dart';
import '../../../core/ui/photo_viewer.dart';
import '../../../core/ui/sheets.dart';
import '../../listings/reviews_section.dart';
import '../../posting/post_flow.dart';
import '../../../core/ui/app_spinner.dart';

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
  bool _busyMessage = false;
  bool _busyContact = false;
  _Tab _tab = _Tab.listings;

  final List<ReviewItem> _reviews = [];
  bool _reviewsLoaded = false;
  bool _reviewsMore = false;
  final List<Recommender> _recs = [];
  bool _recsLoaded = false;
  bool _recsMore = false;
  bool _loadingMore = false;

  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    _load();
    _feed.refresh();
    _live = liveRefresh({Topic.listings, Topic.reviews}, () async {
      await Future.wait([_feed.refreshSilently(), _load(silent: true)]);
    });
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 500) _more();
    });
  }

  @override
  void dispose() {
    _live.cancel();
    _scroll.dispose();
    _feed.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    try {
      final p = await _profiles.publicProfile(widget.userId);
      if (!mounted) return;
      setState(() {
        _p = p;
        _loading = false;
      });
    } catch (e, st) {
      reportError(e, st, where: 'public_profile');
      if (mounted && !silent) {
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

  Future<void> _message() async {
    if (!await requireAuth(context, reason: 'Create an account to message sellers.')) return;
    setState(() => _busyMessage = true);
    try {
      final id = await locator<ChatRepository>().startDirectConversation(widget.userId);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(conversationId: id)));
    } catch (e, st) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
      reportError(e, st, where: 'start_direct_conversation');
    } finally {
      if (mounted) setState(() => _busyMessage = false);
    }
  }

  Future<({String? whatsapp, String? meetingArea})?> _fetchContact() async {
    if (!await requireAuth(context, reason: 'Create an account to contact sellers.')) return null;
    setState(() => _busyContact = true);
    try {
      return await _profiles.contact(widget.userId);
    } catch (e, st) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
      reportError(e, st, where: 'profile_contact');
      return null;
    } finally {
      if (mounted) setState(() => _busyContact = false);
    }
  }

  Future<void> _writeReview() async {
    if (!await requireAuth(context, reason: 'Create an account to review sellers.')) return;
    if (!mounted) return;
    final p = _p!;
    final saved = await showReviewSheet(context, sellerId: p.id, sellerName: p.name);
    if (!saved || !mounted) return;
    _reviews.clear();
    _reviewsLoaded = false;
    await _load();
    if (_tab == _Tab.reviews) await _selectTab(_Tab.reviews);
  }

  Future<void> _whatsapp() async {
    final c = await _fetchContact();
    if (c == null || !mounted) return;
    final number = c.whatsapp;
    if (number == null || number.isEmpty) {
      showAppSnack(context, 'This seller has no WhatsApp number on file. Use Message instead.', isError: true);
      return;
    }
    final text = 'Hi ${_p?.name ?? ''}, I found you on UNI-SHOP. ${AppConfig.profileBaseUrl}/${widget.userId}';
    final ok = await launchUrl(Uri.parse('https://wa.me/${number.replaceAll('+', '')}?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication);
    if (!ok && mounted) showAppSnack(context, 'WhatsApp could not be opened on this phone.', isError: true);
  }

  Future<void> _showContact() async {
    final c = await _fetchContact();
    if (c == null || !mounted) return;
    await showAppSheet<void>(
      context: context,
      builder: (ctx) {
        final p = ctx.palette;
        Widget row(String icon, String label, String value, {VoidCallback? onTap, String? action}) => ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg),
              leading: AppIcon(icon, color: p.ink),
              title: Text(value, style: ctx.text.titleMedium),
              subtitle: Text(label, style: ctx.text.bodySmall),
              trailing: action == null ? null : Text(action, style: ctx.text.labelMedium?.copyWith(color: p.link)),
              onTap: onTap,
            );
        final number = c.whatsapp;
        final area = c.meetingArea;
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm), child: const SheetHeading(icon: AppIcons.phone, title: 'Contact details')),
            if (number != null && number.isNotEmpty)
              row(AppIcons.whatsapp, 'WhatsApp', number, action: 'Copy', onTap: () async {
                await Clipboard.setData(ClipboardData(text: number));
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  showAppSnack(context, 'Number copied.');
                }
              }),
            if (area != null && area.isNotEmpty) row(AppIcons.mapPin, 'Usual meeting spot', area),
            if ((number == null || number.isEmpty) && (area == null || area.isEmpty))
              Padding(padding: const EdgeInsets.all(Space.lg), child: Text('This seller has not shared contact details. Use Message instead.', style: ctx.text.bodyMedium)),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.lg),
              child: Text('Never pay in advance. Meet in a public place on campus.', style: ctx.text.bodySmall),
            ),
          ]),
        );
      },
    );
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
    return AppScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: appBarBack(context),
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
              ? StateMessage.loadFailed(what: 'this profile', onRetry: _load)
              : profile == null
                  ? StateMessage(icon: AppIcons.user, title: 'Profile not available', message: 'This person may have left UNI-SHOP or not finished setting up.', actionLabel: 'Go back', onAction: () => Navigator.of(context).pop())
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
                            SliverToBoxAdapter(child: _Header(profile: profile, busy: _busyRecommend, busyMessage: _busyMessage, busyContact: _busyContact, onRecommend: _toggleRecommend, onMessage: _message, onWhatsapp: _whatsapp, onContact: _showContact, onEdit: () async {
                              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EditProfileScreen()));
                              _load();
                            })),
                            SliverToBoxAdapter(
                              child: _InlineTabs(
                                selected: _tab.index,
                                onSelect: (i) => _selectTab(_Tab.values[i]),
                                labels: [
                                  ('Listings', formatCount(profile.listingCount)),
                                  ('Reviews', formatCount(profile.ratingCount)),
                                  ('Recommended', formatCount(profile.recommendCount)),
                                ],
                              ),
                            ),
                            const SliverToBoxAdapter(child: SizedBox(height: Space.md)),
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
            emptyMessage: profile.isMe ? 'Post your first product or service and it shows up here.' : 'This person has nothing for sale right now. You can message them to ask.',
            emptyActionLabel: profile.isMe ? 'Post a listing' : (profile.isSeller ? 'Message ${profile.name.split(' ').first}' : null),
            onEmptyAction: profile.isMe
                ? () async {
                    if (await startPosting(context)) {
                      _feed.refresh();
                      _load(silent: true);
                    }
                  }
                : _message,
          ),
        ];
      case _Tab.reviews:
        if (!_reviewsLoaded) return [const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(Space.xl), child: Center(child: AppSpinner())))];
        if (_reviews.isEmpty) return [SliverFillRemaining(hasScrollBody: false, child: StateMessage(icon: AppIcons.star, title: 'No reviews yet', message: profile.isMe ? 'Reviews from buyers show up here.' : 'Reviews of this seller show up here.', actionLabel: profile.isMe ? null : 'Write a review', onAction: profile.isMe ? null : _writeReview))];
        return [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
              child: Row(children: [
                AppIcon(AppIcons.star, size: 18, color: Brand.orange, filled: true),
                const SizedBox(width: Space.sm),
                Text(profile.ratingAvg.toStringAsFixed(1), style: context.text.titleMedium),
                const SizedBox(width: Space.sm),
                Text('from ${formatCount(profile.ratingCount)} ${profile.ratingCount == 1 ? 'review' : 'reviews'}', style: context.text.bodySmall),
              ]),
            ),
          ),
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
                      UserAvatar(name: r.name, path: r.avatarPath, size: 40),
                      const SizedBox(width: Space.md),
                      Flexible(child: Text(r.name, overflow: TextOverflow.ellipsis, style: context.text.titleMedium)),
                      const SizedBox(width: Space.sm),
                      VerifiedBadge(verified: r.verified, compact: true),
                      const Spacer(),
                      Text(timeAgo(r.createdAt), style: context.text.bodySmall),
                    ]),
                  ),
                  const SizedBox(height: Space.xs),
                  Row(children: [for (var s = 1; s <= 5; s++) AppIcon(AppIcons.star, size: 16, color: s <= r.rating ? Brand.orange : p.border, filled: s <= r.rating)]),
                  if ((r.comment ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: Space.sm), child: Text(r.comment!, style: context.text.bodyMedium)),
                ]),
              );
            },
          ),
        ];
      case _Tab.recommendations:
        if (!_recsLoaded) return [const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(Space.xl), child: Center(child: AppSpinner())))];
        if (_recs.isEmpty) return [SliverFillRemaining(hasScrollBody: false, child: StateMessage(icon: AppIcons.heart, title: 'No recommendations yet', message: profile.isMe ? 'When people recommend you, they show up here.' : 'Anyone can recommend this person.', actionLabel: (!profile.isMe && profile.allowRecommendations && !profile.iRecommend) ? 'Recommend ${profile.name.split(' ').first}' : null, onAction: _toggleRecommend))];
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
  const _Header({
    required this.profile,
    required this.busy,
    required this.busyMessage,
    required this.busyContact,
    required this.onRecommend,
    required this.onMessage,
    required this.onWhatsapp,
    required this.onContact,
    required this.onEdit,
  });
  final PublicProfile profile;
  final bool busy;
  final bool busyMessage;
  final bool busyContact;
  final VoidCallback onRecommend;
  final VoidCallback onMessage;
  final VoidCallback onWhatsapp;
  final VoidCallback onContact;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final repo = locator<ProfileRepository>();
    final cover = repo.avatarUrl(profile.coverPath);
    final avatar = repo.avatarUrl(profile.avatarPath);
    final showRecommend = profile.allowRecommendations || profile.iRecommend;
    Widget recommendButton({bool compact = false}) => AppButton(
          label: profile.iRecommend ? 'Recommended' : 'Recommend',
          variant: profile.iRecommend ? AppButtonVariant.outlined : AppButtonVariant.primary,
          compact: compact,
          height: _actionHeight,
          loading: busy,
          leading: AppIcon(AppIcons.heart, size: 18, color: profile.iRecommend ? p.ink : p.onAccent, filled: profile.iRecommend),
          onPressed: onRecommend,
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 40), // room for the avatar that overlaps the cover, inside the tappable area
        child: Stack(clipBehavior: Clip.none, children: [
        // On the website the page is wide, so the cover keeps a modest height instead of growing with the width.
        LayoutBuilder(builder: (context, box) {
          final height = kIsWeb ? math.min(box.maxWidth / 2.6, 170.0) : box.maxWidth / 2.6;
          return SizedBox(
            height: height,
            width: double.infinity,
            child: cover == null
                ? Container(color: p.surfaceAlt)
                : Stack(fit: StackFit.expand, children: [
                    GestureDetector(
                      onTap: () => showPhotoViewer(context, url: cover, label: 'Cover photo of ${profile.name}'),
                      child: NetImage(imageUrl: cover, fit: BoxFit.cover, placeholder: (_, __) => Container(color: p.surfaceAlt), errorWidget: (_, __, ___) => Container(color: p.surfaceAlt)),
                    ),
                    Positioned(
                      right: Space.sm,
                      bottom: Space.sm,
                      child: EnlargeButton(tooltip: 'View cover photo', onPressed: () => showPhotoViewer(context, url: cover, label: 'Cover photo of ${profile.name}')),
                    ),
                  ]),
          );
        }),
        Positioned(
          left: Space.lg,
          bottom: 0,
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.bg, width: 4)),
              child: GestureDetector(
                onTap: avatar == null ? null : () => showPhotoViewer(context, url: avatar, label: 'Profile photo of ${profile.name}'),
                child: UserAvatar(name: profile.name, path: profile.avatarPath, size: 88),
              ),
            ),
            if (avatar != null)
              Positioned(
                right: -2,
                bottom: -2,
                child: EnlargeButton(size: 30, tooltip: 'View profile photo', onPressed: () => showPhotoViewer(context, url: avatar, label: 'Profile photo of ${profile.name}')),
              ),
          ]),
        ),
      ])),
      const SizedBox(height: 8),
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
          const SizedBox(height: Space.lg),
          if (profile.isMe)
            AppButton(label: 'Edit profile', height: _actionHeight, variant: AppButtonVariant.outlined, onPressed: onEdit)
          else ...[
            if (profile.isSeller) ...[
              // One slim row: the main action takes the free space, the quick actions are fixed size squares.
              // Nothing wraps or overflows on narrow phones or large text sizes.
              Row(children: [
                Expanded(
                  child: AppButton(
                    label: 'Message',
                    height: _actionHeight,
                    loading: busyMessage,
                    leading: AppIcon(AppIcons.message, size: 18, color: p.onAccent),
                    onPressed: onMessage,
                  ),
                ),
                const SizedBox(width: Space.sm),
                _IconAction(
                  icon: AppIcons.whatsapp,
                  tooltip: 'Chat on WhatsApp',
                  color: const Color(0xFF25D366),
                  onPressed: busyContact ? null : onWhatsapp,
                ),
                const SizedBox(width: Space.sm),
                _IconAction(
                  icon: AppIcons.phone,
                  tooltip: 'Contact details',
                  loading: busyContact,
                  onPressed: onContact,
                ),
                if (showRecommend) ...[
                  const SizedBox(width: Space.sm),
                  _IconAction(
                    icon: AppIcons.heart,
                    tooltip: profile.iRecommend ? 'Recommended, tap to remove' : 'Recommend this seller',
                    loading: busy,
                    selected: profile.iRecommend,
                    color: Brand.orange,
                    onPressed: onRecommend,
                  ),
                ],
              ]),
              if (!showRecommend) ...[const SizedBox(height: Space.sm), Text('This person has turned recommendations off.', style: context.text.bodySmall)],
            ] else if (showRecommend)
              recommendButton()
            else
              Text('This person has turned recommendations off.', style: context.text.bodySmall),
          ],
        ]),
      ),
      const SizedBox(height: Space.lg),
    ]);
  }
}

/// Height shared by every action button on the profile, so they line up and stay slim.
const double _actionHeight = 46;

/// A square quick action with an icon only (tooltip and screen reader label say what it does).
/// Fixed size, so the row never overflows; [color] tints the icon with a brand colour.
class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.loading = false,
    this.selected = false,
  });

  final String icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final bool loading;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onPressed != null;
    final tint = !enabled ? p.muted : (color ?? p.ink);
    final radius = BorderRadius.circular(14);
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: loading ? '$tooltip, loading' : tooltip,
      excludeSemantics: true,
      onTap: enabled ? onPressed : null,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? tint.withAlpha(30) : p.surface,
          shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: selected ? tint : p.border, width: selected ? 1.5 : 1)),
          child: InkWell(
            borderRadius: radius,
            onTap: !enabled
                ? null
                : () {
                    if (loading) return;
                    Haptic.tap();
                    onPressed!();
                  },
            child: SizedBox(
              width: _actionHeight,
              height: _actionHeight,
              child: Center(
                child: loading
                    ? AppSpinner(size: 20, color: tint)
                    : AppIcon(icon, size: 22, color: tint, filled: selected),
              ),
            ),
          ),
        ),
      ),
    );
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

/// Underlined tabs on one row. Each shows its name with the count under it.
class _InlineTabs extends StatelessWidget {
  const _InlineTabs({required this.selected, required this.onSelect, required this.labels});
  final int selected;
  final ValueChanged<int> onSelect;
  final List<(String, String)> labels;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == selected,
              label: '${labels[i].$1}, ${labels[i].$2}',
              excludeSemantics: true,
              child: InkWell(
                onTap: () => onSelect(i),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 56),
                  padding: const EdgeInsets.symmetric(vertical: Space.sm),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i == selected ? p.primary : Colors.transparent, width: 3))),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(labels[i].$2, style: context.text.titleMedium?.copyWith(color: i == selected ? p.primary : p.ink)),
                    Text(labels[i].$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelMedium?.copyWith(color: i == selected ? p.primary : p.muted, fontWeight: i == selected ? FontWeight.w700 : null)),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) => ListView(children: [
        LayoutBuilder(builder: (context, box) => SizedBox(height: kIsWeb ? math.min(box.maxWidth / 2.6, 170.0) : box.maxWidth / 2.6, child: const Skeleton(radius: 0))),
        const Padding(padding: EdgeInsets.all(Space.lg), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(height: 40), Skeleton(height: 28, width: 220), SizedBox(height: Space.md), Skeleton(height: 18, width: 140), SizedBox(height: Space.xl), Skeleton(height: 80)])),
      ]);
}
