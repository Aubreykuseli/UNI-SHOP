import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
import '../../core/utils/mobile_network.dart';
import '../../core/utils/validators.dart';
import 'billing_repository.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/realtime/topic_bus.dart';
import '../../core/ui/sheets.dart';

class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  final _repo = locator<BillingRepository>();
  BillingSummary? _summary;
  List<Plan> _plans = const [];
  String? _planId;
  bool _loading = true;
  bool _error = false;

  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    _load();
    // A payment went through, the plan was extended or ended, or plan prices changed.
    _live = liveRefresh({Topic.billing, Topic.catalog}, () => _load(silent: true));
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
      final r = await Future.wait([_repo.summary(), _repo.plans()]);
      if (!mounted) return;
      setState(() {
        _summary = r[0] as BillingSummary;
        _plans = r[1] as List<Plan>;
        _planId ??= _plans.isEmpty ? null : (_summary!.planId ?? _plans.last.id);
        _loading = false;
      });
    } catch (e, st) {
      reportError(e, st, where: 'billing_load');
      if (mounted && !silent) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  Future<void> _pay() async {
    final plan = _plans.firstWhere((p) => p.id == _planId);
    final paid = await showAppSheet<bool>(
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
        'past_due' => 'Payment overdue',
        'canceled' => 'Plan cancelled',
        _ => 'Free plan',
      };

  String _statusBody(BillingSummary s) {
    switch (s.status) {
      case 'active':
        return 'Renews or ends on ${shortDate(s.periodEnd!)}. Paying early adds time to your current plan. You can have as many live listings and photos as you like.';
      default:
        return 'You have ${s.liveListings} of ${s.freeLimit} free live listings, products or services, with up to 2 photos each. Choose a plan for more listings and unlimited photos.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = _summary;
    return AppScaffold(
      appBar: AppBar(
        title: Text('Billing', style: context.text.titleLarge),
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: SafeArea(
        child: _loading
            ? const Padding(padding: EdgeInsets.all(Space.lg), child: Column(children: [Skeleton(height: 110), SizedBox(height: Space.lg), Skeleton(height: 90), SizedBox(height: Space.md), Skeleton(height: 90)]))
            : _error || s == null
                ? StateMessage.loadFailed(what: 'billing', onRetry: _load)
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
  late Future<List<MobileOperator>> _ops;
  List<MobileOperator> _loaded = const [];

  /// Set only when the person taps a provider. The number's network wins again as soon as it changes.
  String? _pickedRef;
  late String _mobile = session.profile?.phone ?? '';
  _PayStage _stage = _PayStage.form;
  bool _busy = false;
  String? _error;
  String? _paymentId;
  Timer? _poll;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    _loadOperators();
  }

  void _loadOperators() {
    _ops = _repo.operators();
    _ops.then((l) {
      if (mounted) setState(() => _loaded = l);
    }, onError: (_) {/* the builder shows the retry notice */});
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  MobileNetwork? get _network => MalawiMobile.network(_mobile);

  /// The provider in use: the one tapped, otherwise the one the number belongs to.
  MobileOperator? get _operator {
    if (_pickedRef != null) {
      for (final o in _loaded) {
        if (o.refId == _pickedRef) return o;
      }
    }
    final n = _network;
    if (n != null) {
      for (final o in _loaded) {
        if (o.network == n) return o;
      }
    }
    return null;
  }

  /// The number belongs to one network but the other provider is selected.
  String? get _mismatch {
    final n = _network;
    final o = _operator;
    if (n == null || o == null || o.network == null || o.network == n) return null;
    return 'This number belongs to ${n.label}. Choose ${n.label} to continue.';
  }

  bool get _canSend => Validators.normalizePhone(_mobile) != null && _operator != null && _mismatch == null;

  void _onPhone(String v) {
    final before = _network;
    _mobile = v;
    setState(() {
      if (_network != null && _network != before) _pickedRef = null;
      _error = null;
    });
  }

  Future<void> _start() async {
    final op = _operator;
    if (!(_form.currentState?.validate() ?? false) || op == null) {
      if (op == null) setState(() => _error = 'Choose your mobile money provider.');
      return;
    }
    if (_mismatch != null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await _repo.charge(planId: widget.plan.id, operator: op, mobile: Validators.normalizePhone(_mobile)!);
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
      padding: EdgeInsets.fromLTRB(Space.xl, Space.xxl + Space.lg, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: SingleChildScrollView(
        child: switch (_stage) {
          _PayStage.form => Form(
              key: _form,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Pay ${formatMwk(widget.plan.priceMwk)}', style: context.text.headlineSmall),
                const SizedBox(height: Space.xs),
                Text('${widget.plan.name} plan, ${widget.plan.days} days', style: context.text.bodyMedium?.copyWith(color: p.muted)),
                const SizedBox(height: Space.xl),
                FutureBuilder<List<MobileOperator>>(
                  future: _ops,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) return const Skeleton(height: 52);
                    if (snap.hasError || (snap.data ?? []).isEmpty) {
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const InlineNotice('We could not load the mobile money providers. Check your connection and try again.'),
                        const SizedBox(height: Space.md),
                        AppButton(label: 'Try again', variant: AppButtonVariant.outlined, expand: false, onPressed: () => setState(_loadOperators)),
                      ]);
                    }
                    final ops = snap.data!;
                    final current = _operator;
                    final tiles = [
                      for (final o in ops)
                        _OperatorTile(
                          label: o.name,
                          selected: current?.refId == o.refId,
                          onTap: () => setState(() {
                            _pickedRef = o.refId;
                            _error = null;
                          }),
                        ),
                    ];
                    // Providers share one line, each taking an equal part of the width.
                    if (tiles.length <= 3) {
                      return Row(children: [
                        for (var i = 0; i < tiles.length; i++) ...[
                          if (i > 0) const SizedBox(width: Space.sm),
                          Expanded(child: tiles[i]),
                        ],
                      ]);
                    }
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (var i = 0; i < tiles.length; i++) ...[
                          if (i > 0) const SizedBox(width: Space.sm),
                          SizedBox(width: 140, child: tiles[i]),
                        ],
                      ]),
                    );
                  },
                ),
                const SizedBox(height: Space.lg),
                AppTextField(
                  label: 'Mobile money number',
                  icon: AppIcons.phone,
                  hint: '0999 123 456',
                  helper: _network == null ? null : '${_network!.label} number',
                  initialValue: MalawiMobile.format(_mobile),
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  inputFormatters: const [MalawiPhoneFormatter()],
                  validator: Validators.phone,
                  onChanged: _onPhone,
                  onSubmitted: (_) {
                    if (_canSend) _start();
                  },
                ),
                if (_mismatch != null) ...[const SizedBox(height: Space.md), InlineNotice(_mismatch!)],
                if (_error != null) ...[const SizedBox(height: Space.md), InlineNotice(_error!)],
                const SizedBox(height: Space.xl),
                AppButton(label: 'Send payment prompt', loading: _busy, onPressed: _canSend ? _start : null),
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

/// One provider choice. Fills with the brand colour when selected.
class _OperatorTile extends StatelessWidget {
  const _OperatorTile({required this.label, required this.selected, required this.onTap});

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
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: Radii.rSm,
          onTap: () {
            Haptic.tap();
            onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: Space.sm),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? p.primary : Colors.transparent,
              borderRadius: Radii.rSm,
              border: Border.all(color: selected ? p.primary : p.border, width: selected ? 1.5 : 1),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: context.text.labelMedium?.copyWith(color: selected ? p.onPrimary : p.ink),
            ),
          ),
        ),
      ),
    );
  }
}
