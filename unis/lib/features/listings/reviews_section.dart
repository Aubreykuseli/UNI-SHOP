import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/app_text_field.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/verified_badge.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import '../auth/presentation/auth_helpers.dart';
import '../deals/deals_repository.dart';
import '../home/data/listings_repository.dart';
import '../profile/presentation/public_profile_screen.dart';
import '../../core/realtime/topic_bus.dart';
import '../../core/ui/sheets.dart';
import '../../core/ui/app_spinner.dart';
import '../auth/presentation/registration/user_avatar.dart';

class ReviewsSection extends StatefulWidget {
  const ReviewsSection({super.key, required this.detail, required this.onChanged});
  final ListingDetail detail;
  final VoidCallback onChanged;

  @override
  State<ReviewsSection> createState() => _ReviewsSectionState();
}

class _ReviewsSectionState extends State<ReviewsSection> {
  final _repo = locator<ListingsRepository>();
  final List<ReviewItem> _items = [];
  bool _loading = true;
  bool _error = false;
  bool _more = false;

  /// How many reviews the card shows before "View more reviews" opens the full list.
  static const _preview = 3;

  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    _load();
    _live = liveRefresh({Topic.reviews}, () async {
      if (mounted) await _load(silent: true);
    });
  }

  @override
  void dispose() {
    _live.cancel();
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
      final page = await _repo.reviews(widget.detail.sellerId, limit: 5);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page);
        _more = page.length > _preview;
        _loading = false;
      });
    } catch (_) {
      if (mounted && !silent) setState(() => (_loading = false, _error = true));
    }
  }

  Future<void> _write() async {
    if (!await requireAuth(context, reason: 'Create an account to review sellers.')) return;
    if (!mounted) return;
    final saved = await showReviewSheet(context, sellerId: widget.detail.sellerId, listingId: widget.detail.id, sellerName: widget.detail.sellerName);
    if (saved) {
      await _load();
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = widget.detail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(child: Text('Seller reviews', style: context.text.titleLarge)),
          if (!d.isOwner) TextButton(onPressed: _write, child: const Text('Write a review')),
        ]),
        if (d.ratingCount > 0)
          Row(children: [
            AppIcon(AppIcons.star, size: 18, color: Brand.orange, filled: true),
            const SizedBox(width: Space.xs),
            Text('${d.ratingAvg.toStringAsFixed(1)}  (${d.ratingCount})', style: context.text.titleMedium),
          ]),
        const SizedBox(height: Space.md),
        if (_loading)
          const Center(child: Padding(padding: EdgeInsets.all(Space.lg), child: AppSpinner()))
        else if (_error)
          Row(children: [Expanded(child: Text('We could not load reviews.', style: context.text.bodyMedium)), TextButton(onPressed: _load, child: const Text('Try again'))])
        else if (_items.isEmpty)
          Text('No reviews yet.', style: context.text.bodyMedium?.copyWith(color: p.muted))
        else ...[
          for (final r in _items.take(_preview)) _ReviewCard(r),
          if (_more || d.ratingCount > _preview)
            AppButton(
              label: 'View more reviews',
              variant: AppButtonVariant.outlined,
              onPressed: () => showAppSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => _AllReviewsModal(sellerId: d.sellerId, sellerName: d.sellerName, ratingAvg: d.ratingAvg, ratingCount: d.ratingCount),
              ),
            ),
        ],
      ],
    );
  }
}

/// One review: reviewer, time, stars and comment.
class _ReviewCard extends StatelessWidget {
  const _ReviewCard(this.r);
  final ReviewItem r;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(bottom: Space.md),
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
        if (r.verifiedPurchase)
          Padding(padding: const EdgeInsets.only(bottom: 2), child: Text('Verified purchase', style: context.text.labelMedium?.copyWith(color: p.success))),
        Semantics(
          label: '${r.rating} out of 5 stars',
          child: Row(children: [for (var i = 1; i <= 5; i++) AppIcon(AppIcons.star, size: 16, color: i <= r.rating ? Brand.orange : p.border, filled: i <= r.rating)]),
        ),
        if ((r.comment ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: Space.sm), child: Text(r.comment!, style: context.text.bodyMedium)),
      ]),
    );
  }
}

/// Every review for the seller in a scrollable modal (dialog on the website, sheet on phones).
/// Older reviews load as the list is scrolled to the end.
class _AllReviewsModal extends StatefulWidget {
  const _AllReviewsModal({required this.sellerId, required this.sellerName, required this.ratingAvg, required this.ratingCount});
  final String sellerId;
  final String sellerName;
  final double ratingAvg;
  final int ratingCount;

  @override
  State<_AllReviewsModal> createState() => _AllReviewsModalState();
}

class _AllReviewsModalState extends State<_AllReviewsModal> {
  static const _page = 15;
  final _repo = locator<ListingsRepository>();
  final _scroll = ScrollController();
  final List<ReviewItem> _items = [];
  bool _loading = true;
  bool _error = false;
  bool _more = false;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_more && !_loadingMore && _scroll.hasClients && _scroll.position.extentAfter < 240) _loadMore();
    });
    _first();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _first() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final page = await _repo.reviews(widget.sellerId, limit: _page);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page);
        _more = page.length >= _page;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => (_loading = false, _error = true));
    }
  }

  Future<void> _loadMore() async {
    if (_items.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _repo.reviews(widget.sellerId, after: _items.last.createdAt, limit: _page);
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _more = page.length >= _page;
      });
    } catch (_) {/* keep what is loaded */} finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.75;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SheetHeading(icon: AppIcons.star, title: 'Reviews for ${widget.sellerName}'),
          if (widget.ratingCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Row(children: [
                AppIcon(AppIcons.star, size: 18, color: Brand.orange, filled: true),
                const SizedBox(width: Space.xs),
                Text('${widget.ratingAvg.toStringAsFixed(1)}  (${widget.ratingCount})', style: context.text.titleMedium),
              ]),
            ),
          const SizedBox(height: Space.md),
          Flexible(
            child: _loading
                ? const Center(child: Padding(padding: EdgeInsets.all(Space.xl), child: AppSpinner()))
                : _error
                    ? Row(children: [Expanded(child: Text('We could not load reviews.', style: context.text.bodyMedium)), TextButton(onPressed: _first, child: const Text('Try again'))])
                    : _items.isEmpty
                        ? Text('No reviews yet.', style: context.text.bodyMedium?.copyWith(color: p.muted))
                        : Scrollbar(
                            controller: _scroll,
                            thumbVisibility: true,
                            child: ListView(
                              controller: _scroll,
                              shrinkWrap: true,
                              padding: const EdgeInsets.only(right: Space.sm),
                              children: [
                                for (final r in _items) _ReviewCard(r),
                                if (_loadingMore) const Padding(padding: EdgeInsets.all(Space.md), child: Center(child: AppSpinner())),
                              ],
                            ),
                          ),
          ),
        ]),
      ),
    );
  }
}

/// The review form for one confirmed deal. Returns true when the review was sent.
Future<bool> showReviewSheet(BuildContext context, {required String sellerId, String? dealId, String? listingId, required String sellerName}) async {
  final saved = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ReviewForm(sellerId: sellerId, dealId: dealId, listingId: listingId, sellerName: sellerName),
  );
  return saved == true;
}

class _ReviewForm extends StatefulWidget {
  const _ReviewForm({required this.sellerId, this.dealId, this.listingId, required this.sellerName});
  final String sellerId;
  final String? dealId;
  final String? listingId;
  final String sellerName;

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  int _rating = 0;
  String _comment = '';
  bool _flagged = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await DealsRepository(locator<SupabaseClient>()).submitReview(sellerId: widget.sellerId, dealId: widget.dealId, listingId: widget.listingId, rating: _rating, comment: _comment);
      if (!mounted) return;
      final messenger = context;
      Navigator.of(context).pop(true);
      showAppSnack(messenger, 'Your review has been posted.');
    } catch (e, st) {
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'review');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SheetHeading(icon: AppIcons.star, title: 'Review ${widget.sellerName}'),
          const SizedBox(height: Space.lg),
          Row(children: [
            for (var i = 1; i <= 5; i++)
              Semantics(
                button: true,
                label: '$i star${i > 1 ? 's' : ''}',
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: Radii.rMd,
                  onTap: () {
                    Haptic.toggle();
                    setState(() => _rating = i);
                  },
                  child: SizedBox(height: 48, width: 48, child: Center(child: AppIcon(AppIcons.star, size: 32, color: i <= _rating ? Brand.orange : p.border, filled: i <= _rating))),
                ),
              ),
          ]),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Comment (optional)',
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            moderated: true,
            onFlagChanged: (f) => setState(() => _flagged = f),
            onChanged: (v) => _comment = v,
          ),
          if (_error != null) ...[const SizedBox(height: Space.md), InlineNotice(_error!)],
          const SizedBox(height: Space.lg),
          AppButton(label: 'Submit review', loading: _busy, onPressed: (_rating == 0 || _flagged) ? null : _submit),
        ]),
      ),
    );
  }
}
