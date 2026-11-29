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
  bool _loadingMore = false;

  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    _load();
    _live = liveRefresh({Topic.reviews}, () async {
      if (mounted && _items.length <= 5) await _load(silent: true);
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
        _more = page.length >= 5;
        _loading = false;
      });
    } catch (_) {
      if (mounted && !silent) setState(() => (_loading = false, _error = true));
    }
  }

  Future<void> _loadMore() async {
    if (_items.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _repo.reviews(widget.detail.sellerId, after: _items.last.createdAt, limit: 10);
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _more = page.length >= 10;
      });
    } catch (_) {/* keep list */} finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _write() async {
    if (!await requireAuth(context, reason: 'Create an account to review sellers.')) return;
    if (!mounted) return;
    final List<ReviewableDeal> deals;
    try {
      deals = await DealsRepository(locator<SupabaseClient>()).reviewableDeals(widget.detail.sellerId);
    } catch (e, st) {
      reportError(e, st, where: 'reviewable_deals');
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
      return;
    }
    if (!mounted) return;
    if (deals.isEmpty) {
      await showModalBottomSheet<void>(
        context: context,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Reviews come after a purchase', style: c.text.headlineSmall),
              const SizedBox(height: Space.sm),
              Text(
                'Only people who bought from a seller can review them. After you chat and agree a deal, the seller marks the listing as sold to you. Confirm it in the chat, then you can leave a review here.',
                style: c.text.bodyLarge?.copyWith(color: c.palette.muted),
              ),
              const SizedBox(height: Space.xl),
              AppButton(label: 'Got it', onPressed: () => Navigator.pop(c)),
            ]),
          ),
        ),
      );
      return;
    }
    final deal = deals.firstWhere((x) => x.listingId == widget.detail.id, orElse: () => deals.first);
    final saved = await showReviewSheet(context, dealId: deal.id, sellerName: widget.detail.sellerName);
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
          const Center(child: Padding(padding: EdgeInsets.all(Space.lg), child: CircularProgressIndicator(strokeWidth: 2.6)))
        else if (_error)
          Row(children: [Expanded(child: Text('Could not load reviews.', style: context.text.bodyMedium)), TextButton(onPressed: _load, child: const Text('Retry'))])
        else if (_items.isEmpty)
          Text('No reviews yet.', style: context.text.bodyMedium?.copyWith(color: p.muted))
        else ...[
          for (final r in _items)
            Container(
              margin: const EdgeInsets.only(bottom: Space.md),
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
                if (r.verifiedPurchase)
                  Padding(padding: const EdgeInsets.only(bottom: 2), child: Text('Verified purchase', style: context.text.labelMedium?.copyWith(color: p.success))),
                Semantics(
                  label: '${r.rating} out of 5 stars',
                  child: Row(children: [for (var i = 1; i <= 5; i++) AppIcon(AppIcons.star, size: 16, color: i <= r.rating ? Brand.orange : p.border, filled: i <= r.rating)]),
                ),
                if ((r.comment ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: Space.sm), child: Text(r.comment!, style: context.text.bodyMedium)),
              ]),
            ),
          if (_more) AppButton(label: 'Show more', variant: AppButtonVariant.outlined, loading: _loadingMore, onPressed: _loadMore),
        ],
      ],
    );
  }
}

/// The review form for one confirmed deal. Returns true when the review was sent.
Future<bool> showReviewSheet(BuildContext context, {required String dealId, required String sellerName}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ReviewForm(dealId: dealId, sellerName: sellerName),
  );
  return saved == true;
}

class _ReviewForm extends StatefulWidget {
  const _ReviewForm({required this.dealId, required this.sellerName});
  final String dealId;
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
      final status = await DealsRepository(locator<SupabaseClient>()).submitReview(dealId: widget.dealId, rating: _rating, comment: _comment);
      if (!mounted) return;
      final messenger = context;
      Navigator.of(context).pop(true);
      showAppSnack(messenger, status == 'held' ? 'Thanks. Your review will show after a quick check.' : 'Thanks for your review.');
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
          Text('Review ${widget.sellerName}', style: context.text.headlineSmall),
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
