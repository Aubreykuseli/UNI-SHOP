import 'dart:async';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/app_text_field.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/skeleton.dart';
import '../../core/ui/state_message.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import 'billing_repository.dart';

class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  final _repo = locator<BillingRepository>();
  BillingSummary? _summary;
  List<Plan> _plans = const [];
  final List<Payment> _payments = [];
  String? _planId;
  bool _loading = true;
  bool _error = false;
  bool _moreHistory = false;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final r = await Future.wait([_repo.summary(), _repo.plans(), _repo.payments()]);
      if (!mounted) return;
      setState(() {
        _summary = r[0] as BillingSummary;
        _plans = r[1] as List<Plan>;
        final pay = r[2] as List<Payment>;
        _payments
          ..clear()
          ..addAll(pay);
        _moreHistory = pay.length >= 15;
        _planId ??= _plans.isEmpty ? null : (_summary!.planId ?? _plans.last.id);
        _loading = false;
      });
    } catch (e, st) {
      reportError(e, st, where: 'billing_load');
      if (mounted) {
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
        _moreHistory = page.length >= 15;
      });
    } catch (_) {/* keep list */} finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _pay() async {
    final plan = _plans.firstWhere((p) => p.id == _planId);
    final paid = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => _PaySheet(plan: plan),
    );
    if (paid == true) {
      await session.refreshProfile();
      await _load();
    } else {
      await _load();
    }
  }

  String _statusTitle(BillingSummary s) => switch (s.status) {
        'active' => 'Plan active',
        'trialing' => 'Free trial',
        'past_due' => 'Payment overdue',
        'canceled' => 'Plan canceled',
        _ => 'No active plan',
      };

  String _statusBody(BillingSummary s) {
    switch (s.status) {
      case 'active':
        return 'Renews or ends on ${shortDate(s.periodEnd!)}. Paying early adds time to your current plan.';
      case 'trialing':
        final days = s.trialEndsAt!.difference(DateTime.now()).inHours;
        return 'Ends ${shortDate(s.trialEndsAt!)} (${days <= 24 ? 'less than a day' : '${(days / 24).ceil()} days'} left). Your listings stay visible while you have a trial or a plan.';
      default:
        return 'Your listings are hidden from other students and you cannot post. Choose a plan to bring them back right away.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = _summary;
    return Scaffold(
      appBar: AppBar(
        title: Text('Billing', style: context.text.titleLarge),
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: SafeArea(
        child: _loading
            ? const Padding(padding: EdgeInsets.all(Space.lg), child: Column(children: [Skeleton(height: 110), SizedBox(height: Space.lg), Skeleton(height: 90), SizedBox(height: Space.md), Skeleton(height: 90)]))
            : _error || s == null
                ? StateMessage(icon: AppIcons.wifiOff, title: 'Could not load billing', message: 'Check your connection and try again.', actionLabel: 'Try again', onAction: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        ContentWidth(
                          maxWidth: 560,
                          padding: const EdgeInsets.all(Space.lg),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(
                              padding: const EdgeInsets.all(Space.lg),
                              decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: s.hasAccess ? p.success : p.accent, width: 1.5)),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  AppIcon(s.hasAccess ? AppIcons.check : AppIcons.alert, color: s.hasAccess ? p.success : p.link),
                                  const SizedBox(width: Space.md),
                                  Expanded(child: Text(_statusTitle(s), style: context.text.titleLarge)),
                                  if (s.planId != null && s.status == 'active') Text(s.planId!.toUpperCase(), style: context.text.labelMedium?.copyWith(color: p.muted)),
                                ]),
                                const SizedBox(height: Space.sm),
                                Text(_statusBody(s), style: context.text.bodyMedium),
                              ]),
                            ),
                            const SizedBox(height: Space.xl),
                            Text(s.status == 'active' ? 'Extend or change plan' : 'Choose a plan', style: context.text.titleLarge),
                            const SizedBox(height: Space.md),
                            for (final plan in _plans)
                              _PlanTile(plan: plan, selected: _planId == plan.id, onTap: () => setState(() => _planId = plan.id)),
                            const SizedBox(height: Space.md),
                            AppButton(
                              label: _planId == null ? 'Pay with mobile money' : 'Pay ${formatMwk(_plans.firstWhere((p) => p.id == _planId).priceMwk)} with mobile money',
                              leading: AppIcon(AppIcons.phone, size: 20, color: p.onAccent),
                              onPressed: _planId == null ? null : _pay,
                            ),
                            const SizedBox(height: Space.sm),
                            Text('You will get a prompt on your phone to approve the payment with your mobile money PIN.', style: context.text.bodySmall),
                            const SizedBox(height: Space.xl),
                            Text('Payment history', style: context.text.titleLarge),
                            const SizedBox(height: Space.sm),
                            if (_payments.isEmpty)
                              Text('No payments yet.', style: context.text.bodyMedium?.copyWith(color: p.muted))
                            else ...[
                              for (final pay in _payments) _PaymentRow(pay),
                              if (_moreHistory) AppButton(label: 'Show more', variant: AppButtonVariant.outlined, loading: _loadingMore, onPressed: _loadMore),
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

class _PlanTile extends StatelessWidget {
  const _PlanTile({required this.plan, required this.selected, required this.onTap});
  final Plan plan;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Semantics(
        button: true,
        selected: selected,
        label: '${plan.name}, ${formatMwk(plan.priceMwk)} for ${plan.days} days',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: Radii.rMd,
          onTap: () {
            Haptic.toggle();
            onTap();
          },
          child: Container(
            padding: const EdgeInsets.all(Space.lg),
            decoration: BoxDecoration(borderRadius: Radii.rMd, color: selected ? p.surfaceAlt : null, border: Border.all(color: selected ? p.primary : p.border, width: selected ? 2 : 1)),
            child: Row(children: [
              Container(
                height: 22,
                width: 22,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: selected ? p.primary : p.border, width: 2)),
                alignment: Alignment.center,
                child: selected ? Container(height: 10, width: 10, decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle)) : null,
              ),
              const SizedBox(width: Space.lg),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(plan.name, style: context.text.titleMedium), Text('${plan.days} days of visible listings', style: context.text.bodySmall)])),
              Text(formatMwk(plan.priceMwk), style: context.text.titleMedium),
            ]),
          ),
        ),
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow(this.pay);
  final Payment pay;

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
        onTap: () => showModalBottomSheet<void>(context: context, builder: (_) => _Receipt(pay)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Row(children: [
            AppIcon(AppIcons.receipt, color: p.muted),
            const SizedBox(width: Space.md),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${pay.planId[0].toUpperCase()}${pay.planId.substring(1)} plan', style: context.text.titleMedium), Text(shortDate(pay.createdAt), style: context.text.bodySmall)])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(formatMwk(pay.amount), style: context.text.titleMedium), Text(label, style: context.text.labelMedium?.copyWith(color: color))]),
          ]),
        ),
      ),
    );
  }
}

class _Receipt extends StatelessWidget {
  const _Receipt(this.pay);
  final Payment pay;

  String get _text => [
        'UNI-SHOP receipt',
        'Plan: ${pay.planId}',
        'Amount: ${formatMwk(pay.amount)}',
        'Status: ${pay.status}',
        'Date: ${shortDate(pay.createdAt)} ${clockTime(pay.createdAt)}',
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
                SizedBox(width: 96, child: Text(line.split(': ').first, style: context.text.bodyMedium?.copyWith(color: p.muted))),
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

enum _PayStage { form, waiting, success, failed }

/// Collects operator and phone number, starts the charge, then waits for approval.
class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.plan});
  final Plan plan;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  final _repo = locator<BillingRepository>();
  final _form = GlobalKey<FormState>();
  late Future<List<MobileOperator>> _ops = _repo.operators();
  MobileOperator? _operator;
  late String _mobile = session.profile?.phone ?? '';
  _PayStage _stage = _PayStage.form;
  bool _busy = false;
  String? _error;
  String? _paymentId;
  Timer? _poll;
  int _ticks = 0;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    if (!(_form.currentState?.validate() ?? false) || _operator == null) {
      if (_operator == null) setState(() => _error = 'Choose your mobile money provider.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await _repo.charge(planId: widget.plan.id, operator: _operator!, mobile: Validators.normalizePhone(_mobile)!);
      _paymentId = id;
      if (!mounted) return;
      setState(() => _stage = _PayStage.waiting);
      _startPolling();
    } catch (e, st) {
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'charge');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startPolling() {
    _ticks = 0;
    _poll = Timer.periodic(const Duration(seconds: 4), (t) async {
      _ticks++;
      try {
        // Every second check also asks the server to confirm with PayChangu.
        if (_ticks % 2 == 0) await _repo.verify(_paymentId!);
        final pay = await _repo.payment(_paymentId!);
        if (!mounted || pay == null) return;
        if (pay.status == 'success') {
          t.cancel();
          Haptic.success();
          setState(() => _stage = _PayStage.success);
        } else if (pay.status == 'failed' || pay.status == 'expired') {
          t.cancel();
          Haptic.error();
          setState(() {
            _stage = _PayStage.failed;
            _error = pay.status == 'expired' ? 'The payment prompt timed out.' : 'The payment was not approved.';
          });
        } else if (_ticks >= 50) {
          t.cancel();
          setState(() {
            _stage = _PayStage.failed;
            _error = 'We did not get a confirmation. If money left your account it will show up in Billing shortly.';
          });
        }
      } catch (_) {/* try again on the next tick */}
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: SingleChildScrollView(
        child: switch (_stage) {
          _PayStage.form => Form(
              key: _form,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Pay ${formatMwk(widget.plan.priceMwk)}', style: context.text.headlineSmall),
                Text('${widget.plan.name} plan, ${widget.plan.days} days', style: context.text.bodyMedium?.copyWith(color: p.muted)),
                const SizedBox(height: Space.xl),
                FutureBuilder<List<MobileOperator>>(
                  future: _ops,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) return const Skeleton(height: 52);
                    if (snap.hasError || (snap.data ?? []).isEmpty) {
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const InlineNotice('Could not load mobile money providers. Check your connection.'),
                        const SizedBox(height: Space.md),
                        AppButton(label: 'Try again', variant: AppButtonVariant.outlined, expand: false, onPressed: () => setState(() => _ops = _repo.operators())),
                      ]);
                    }
                    return Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
                      for (final o in snap.data!)
                        ChoiceChip(
                          label: Text(o.name),
                          selected: _operator?.refId == o.refId,
                          onSelected: (_) => setState(() => _operator = o),
                          selectedColor: p.primary,
                          labelStyle: context.text.labelMedium?.copyWith(color: _operator?.refId == o.refId ? p.onPrimary : p.ink),
                          showCheckmark: false,
                          side: BorderSide(color: _operator?.refId == o.refId ? p.primary : p.border),
                          shape: RoundedRectangleBorder(borderRadius: Radii.rSm),
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                        ),
                    ]);
                  },
                ),
                const SizedBox(height: Space.lg),
                AppTextField(
                  label: 'Mobile money number',
                  icon: AppIcons.phone,
                  initialValue: _mobile,
                  keyboardType: TextInputType.phone,
                  validator: Validators.phone,
                  onChanged: (v) => _mobile = v,
                ),
                if (_error != null) ...[const SizedBox(height: Space.md), InlineNotice(_error!)],
                const SizedBox(height: Space.xl),
                AppButton(label: 'Send payment prompt', loading: _busy, onPressed: _start),
                const SizedBox(height: Space.sm),
                AppButton(label: 'Cancel', variant: AppButtonVariant.text, onPressed: () => Navigator.of(context).pop(false)),
              ]),
            ),
          _PayStage.waiting => Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(height: Space.lg),
              const SizedBox(height: 44, width: 44, child: CircularProgressIndicator(strokeWidth: 4)),
              const SizedBox(height: Space.xl),
              Text('Approve on your phone', style: context.text.headlineSmall),
              const SizedBox(height: Space.sm),
              Text('Enter your mobile money PIN when the prompt appears. This screen updates by itself.', textAlign: TextAlign.center, style: context.text.bodyLarge?.copyWith(color: p.muted)),
              const SizedBox(height: Space.xl),
              AppButton(label: 'Close and check later', variant: AppButtonVariant.text, onPressed: () => Navigator.of(context).pop(false)),
            ]),
          _PayStage.success => Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(height: Space.lg),
              Container(height: 64, width: 64, decoration: BoxDecoration(borderRadius: Radii.rLg, border: Border.all(color: p.success, width: 2)), child: Center(child: AppIcon(AppIcons.check, size: 32, color: p.success))),
              const SizedBox(height: Space.xl),
              Text('Payment received', style: context.text.headlineSmall),
              const SizedBox(height: Space.sm),
              Text('Your plan is active and your listings are visible again.', textAlign: TextAlign.center, style: context.text.bodyLarge?.copyWith(color: p.muted)),
              const SizedBox(height: Space.xl),
              AppButton(label: 'Done', onPressed: () => Navigator.of(context).pop(true)),
            ]),
          _PayStage.failed => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Payment not completed', style: context.text.headlineSmall),
              const SizedBox(height: Space.md),
              InlineNotice(_error ?? 'Something went wrong.'),
              const SizedBox(height: Space.xl),
              AppButton(label: 'Try again', onPressed: () => setState(() {
                _stage = _PayStage.form;
                _error = null;
              })),
              const SizedBox(height: Space.sm),
              AppButton(label: 'Close', variant: AppButtonVariant.text, onPressed: () => Navigator.of(context).pop(false)),
            ]),
        },
      ),
    );
  }
}
