import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/skeleton.dart';
import '../../core/ui/state_message.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import 'billing_repository.dart';
import '../../core/realtime/topic_bus.dart';
import '../../core/ui/sheets.dart';
import 'billing_screen.dart';

/// Every subscription payment the person has made: current plan, totals, filters and a receipt for each.
class PaymentHistoryScreen extends StatefulWidget {
  const PaymentHistoryScreen({super.key});

  @override
  State<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

enum _Filter { all, paid, pending, failed }

class _PaymentHistoryScreenState extends State<PaymentHistoryScreen> {
  final _repo = locator<BillingRepository>();
  BillingSummary? _summary;
  ({int total, int count})? _totals;
  Map<String, Plan> _plans = const {};
  final List<Payment> _payments = [];
  _Filter _filter = _Filter.all;
  bool _loading = true;
  bool _error = false;
  bool _more = false;
  bool _loadingMore = false;

  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    _load();
    // A new payment, or a pending one that was approved or failed, shows up on its own.
    _live = liveRefresh({Topic.billing}, () => _load(silent: true));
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
      final r = await Future.wait([_repo.summary(), _repo.plans(), _repo.payments(), _repo.paidTotals()]);
      if (!mounted) return;
      final pay = r[2] as List<Payment>;
      setState(() {
        _summary = r[0] as BillingSummary;
        _plans = {for (final p in r[1] as List<Plan>) p.id: p};
        _payments
          ..clear()
          ..addAll(pay);
        _more = pay.length >= 15;
        _totals = r[3] as ({int total, int count});
        _loading = false;
      });
    } catch (e, st) {
      reportError(e, st, where: 'payment_history_load');
      if (mounted && !silent) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final page = await _repo.payments(before: _payments.last.createdAt);
      if (!mounted) return;
      setState(() {
        _payments.addAll(page);
        _more = page.length >= 15;
      });
    } catch (_) {/* keep the list */} finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  bool _matches(Payment p) => switch (_filter) {
        _Filter.all => true,
        _Filter.paid => p.status == 'success',
        _Filter.pending => p.status == 'pending',
        _Filter.failed => p.status == 'failed' || p.status == 'expired',
      };

  static const _labels = {_Filter.all: 'All', _Filter.paid: 'Paid', _Filter.pending: 'Pending', _Filter.failed: 'Failed'};

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = _summary;
    final shown = _payments.where(_matches).toList();
    return AppScaffold(
      appBar: AppBar(
        title: Text('Payment history', style: context.text.titleLarge),
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: SafeArea(
        child: _loading
            ? const Padding(padding: EdgeInsets.all(Space.lg), child: Column(children: [Skeleton(height: 100), SizedBox(height: Space.lg), Skeleton(height: 72), SizedBox(height: Space.md), Skeleton(height: 72)]))
            : _error || s == null
                ? StateMessage.loadFailed(what: 'payment history', onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        ContentWidth(
                          maxWidth: 560,
                          padding: const EdgeInsets.all(Space.lg),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _PlanSummary(summary: s, plan: s.planId == null ? null : _plans[s.planId!]),
                            const SizedBox(height: Space.md),
                            Row(children: [
                              Expanded(child: _Stat(label: 'Total paid', value: formatMwk(_totals?.total ?? 0))),
                              const SizedBox(width: Space.md),
                              Expanded(child: _Stat(label: 'Successful payments', value: formatNumber(_totals?.count ?? 0))),
                            ]),
                            const SizedBox(height: Space.xl),
                            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
                              for (final f in _Filter.values)
                                ChoiceChip(
                                  label: Text(_labels[f]!),
                                  selected: _filter == f,
                                  onSelected: (_) => setState(() => _filter = f),
                                  selectedColor: p.primary,
                                  labelStyle: context.text.labelMedium?.copyWith(color: _filter == f ? p.onPrimary : p.ink),
                                  showCheckmark: false,
                                  side: BorderSide(color: _filter == f ? p.primary : p.border),
                                  shape: RoundedRectangleBorder(borderRadius: Radii.rSm),
                                  materialTapTargetSize: MaterialTapTargetSize.padded,
                                ),
                            ]),
                            const SizedBox(height: Space.md),
                            if (shown.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: Space.xl),
                                child: Column(children: [
                                  Text(_payments.isEmpty ? 'No payments yet. When you pay for a plan it will show up here.' : 'No payments match this filter.', textAlign: TextAlign.center, style: context.text.bodyMedium?.copyWith(color: p.muted)),
                                  if (_payments.isEmpty) ...[
                                    const SizedBox(height: Space.lg),
                                    AppButton(label: 'See plans', expand: false, onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BillingScreen()))),
                                  ] else ...[
                                    const SizedBox(height: Space.lg),
                                    AppButton(label: 'Show all payments', expand: false, variant: AppButtonVariant.outlined, onPressed: () => setState(() => _filter = _Filter.all)),
                                  ],
                                ]),
                              )
                            else
                              for (final pay in shown) ...[
                                PaymentRow(pay, plan: _plans[pay.planId]),
                                Divider(height: 1, color: p.border),
                              ],
                            if (_more) ...[
                              const SizedBox(height: Space.lg),
                              AppButton(label: 'Show more', variant: AppButtonVariant.outlined, loading: _loadingMore, onPressed: _loadMore),
                            ],
                            const SizedBox(height: Space.xl),
                          ]),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}

class _PlanSummary extends StatelessWidget {
  const _PlanSummary({required this.summary, required this.plan});
  final BillingSummary summary;
  final Plan? plan;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final active = summary.status == 'active' && summary.periodEnd != null;
    final title = switch (summary.status) {
      'active' => '${plan?.name ?? summary.planId ?? 'Paid'} plan active',
      'past_due' => 'Payment overdue',
      'canceled' => 'Plan cancelled',
      _ => 'Free plan',
    };
    final body = active ? 'Valid until ${shortDate(summary.periodEnd!)}' : '${summary.liveListings} of ${summary.freeLimit} free live listings in use';
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: active ? p.success : p.border, width: active ? 1.5 : 1)),
      child: Row(children: [
        AppIcon(active ? AppIcons.check : AppIcons.card, color: active ? p.success : p.muted),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: context.text.titleMedium), Text(body, style: context.text.bodySmall)])),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: context.text.bodySmall?.copyWith(color: p.muted)),
        const SizedBox(height: 2),
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
      ]),
    );
  }
}

class PaymentRow extends StatelessWidget {
  const PaymentRow(this.pay, {this.plan});
  final Payment pay;
  final Plan? plan;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (label, color) = switch (pay.status) {
      'success' => ('Paid', p.success),
      'pending' => ('Pending', p.link),
      'expired' => ('Expired', p.muted),
      _ => ('Failed', p.error),
    };
    return Semantics(
      button: true,
      label: '${pay.planId} plan, ${formatMwk(pay.amount)}, $label, ${shortDate(pay.createdAt)}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => showAppSheet<void>(context: context, isScrollControlled: true, builder: (_) => PaymentReceipt(pay, plan: plan)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Row(children: [
            AppIcon(AppIcons.receipt, color: p.muted),
            const SizedBox(width: Space.md),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${pay.planId[0].toUpperCase()}${pay.planId.substring(1)} plan', style: context.text.titleMedium), Text(shortDate(pay.createdAt), style: context.text.bodySmall), if (pay.operator != null) Text('${pay.operator}${pay.last4 == null ? '' : ' ••••${pay.last4}'}', style: context.text.bodySmall?.copyWith(color: p.muted))])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(formatMwk(pay.amount), style: context.text.titleMedium), Text(label, style: context.text.labelMedium?.copyWith(color: color))]),
          ]),
        ),
      ),
    );
  }
}

class PaymentReceipt extends StatelessWidget {
  const PaymentReceipt(this.pay, {this.plan});
  final Payment pay;
  final Plan? plan;

  String get _text => [
        'UNI-SHOP receipt',
        'Plan: ${plan?.name ?? pay.planId}',
        if (plan != null) 'Covers: ${plan!.days} days',
        'Amount: ${formatMwk(pay.amount)}',
        'Status: ${switch (pay.status) { 'success' => 'Paid', 'pending' => 'Pending', 'expired' => 'Expired', _ => 'Failed' }}',
        'Started: ${shortDate(pay.createdAt)} ${clockTime(pay.createdAt)}',
        if (pay.completedAt != null) 'Completed: ${shortDate(pay.completedAt!)} ${clockTime(pay.completedAt!)}',
        if (pay.operator != null) 'Paid with: ${pay.operator}${pay.last4 == null ? '' : ' ending ${pay.last4}'}',
        if (pay.reference != null) 'Reference: ${pay.reference}',
      ].join('\n');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Receipt', style: context.text.headlineSmall),
          const SizedBox(height: Space.lg),
          for (final line in _text.split('\n').skip(1))
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 104, child: Text(line.split(': ').first, style: context.text.bodyMedium?.copyWith(color: p.muted))),
                Expanded(child: Text(line.split(': ').skip(1).join(': '), style: context.text.titleMedium)),
              ]),
            ),
          if ((pay.failureReason ?? '').isNotEmpty) Text('Reason: ${pay.failureReason}', style: context.text.bodySmall),
          const SizedBox(height: Space.lg),
          AppButton(label: 'Share receipt', variant: AppButtonVariant.outlined, leading: AppIcon(AppIcons.share, size: 18, color: p.ink), onPressed: () => Share.share(_text, subject: 'UNI-SHOP receipt')),
        ]),
      ),
    );
  }
}

