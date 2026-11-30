import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/utils/errors.dart';
import '../listings/reviews_section.dart';
import 'deals_repository.dart';

/// Shows where a deal stands inside the chat: the buyer confirms, the seller waits or cancels,
/// and after confirmation the buyer can review. Hidden when the chat has no deal.
class DealCard extends StatefulWidget {
  const DealCard({super.key, required this.conversationId, required this.myId, required this.otherName});

  final String conversationId;
  final String myId;
  final String otherName;

  @override
  State<DealCard> createState() => _DealCardState();
}

class _DealCardState extends State<DealCard> {
  final _deals = DealsRepository(locator<SupabaseClient>());
  DealInfo? _deal;
  bool _canReview = false;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await _deals.dealForConversation(widget.conversationId);
      var canReview = false;
      if (d != null && d.status == 'confirmed' && d.buyerId == widget.myId) {
        final list = await _deals.reviewableDeals(d.sellerId);
        canReview = list.any((x) => x.id == d.id);
      }
      if (mounted) {
        setState(() {
          _deal = d;
          _canReview = canReview;
        });
      }
    } catch (_) {/* the card is optional */}
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showAppSnack(context, done);
      await _load();
    } catch (e, st) {
      reportError(e, st, where: 'deal_action');
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _deal;
    if (d == null || d.status == 'declined' || d.status == 'cancelled') return const SizedBox.shrink();
    final p = context.palette;
    final imBuyer = d.buyerId == widget.myId;
    final title = d.listingTitle ?? 'this item';

    late final String heading;
    late final String message;
    var actions = <Widget>[];
    if (d.status == 'pending' && imBuyer) {
      heading = 'Did you buy "$title"?';
      message = '${widget.otherName} marked it as sold to you. Confirm it so your review shows as a verified purchase.';
      actions = [
        Expanded(child: AppButton(label: 'Yes, I bought it', compact: true, loading: _busy, onPressed: () => _run(() => _deals.confirm(d.id, accept: true), 'Purchase confirmed.'))),
        const SizedBox(width: Space.md),
        Expanded(child: AppButton(label: 'No', compact: true, variant: AppButtonVariant.outlined, onPressed: _busy ? null : () => _run(() => _deals.confirm(d.id, accept: false), 'Thanks. The listing is live again.'))),
      ];
    } else if (d.status == 'pending') {
      heading = 'Waiting for ${widget.otherName}';
      message = 'They need to confirm they bought "$title".';
      actions = [
        Expanded(child: AppButton(label: 'Cancel sale', compact: true, variant: AppButtonVariant.outlined, loading: _busy, onPressed: () => _run(() => _deals.cancel(d.id), 'Sale cancelled. The listing is live again.'))),
      ];
    } else if (imBuyer) {
      heading = 'Purchase confirmed';
      message = _canReview ? 'Tell others how it went.' : 'Thank you. Your review is in.';
      if (_canReview) {
        actions = [
          Expanded(
            child: AppButton(
              label: 'Review the seller',
              compact: true,
              onPressed: () async {
                final saved = await showReviewSheet(context, sellerId: d.sellerId, dealId: d.id, sellerName: widget.otherName);
                if (saved) _load();
              },
            ),
          ),
        ];
      }
    } else {
      heading = 'Sold to ${widget.otherName}';
      message = 'They confirmed the purchase.';
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border), color: p.surfaceAlt),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(heading, style: context.text.titleMedium),
        const SizedBox(height: 2),
        Text(message, style: context.text.bodySmall),
        if (actions.isNotEmpty) ...[const SizedBox(height: Space.md), Row(children: actions)],
      ]),
    );
  }
}
