import '../../../../core/ui/network_banner.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/icons.dart';
import '../../../../core/ui/layout.dart';
import '../../../../core/utils/errors.dart';
import '../../data/auth_repository.dart';
import '../../data/profile_repository.dart';
import 'registration_controller.dart';
import 'wizard_steps.dart';
import '../../../../core/ui/app_scaffold.dart';

/// The sign up wizard. Also runs "finish profile" for social sign in and the
/// seller upgrade flow, with the same steps and the same validation.
class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key, required this.mode});

  final WizardMode mode;

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  late final RegistrationController _c = RegistrationController(
    mode: widget.mode,
    auth: locator<AuthRepository>(),
    profiles: locator<ProfileRepository>(),
    session: session,
  );
  final Map<WizardStep, GlobalKey<FormState>> _keys = {
    for (final s in WizardStep.values) s: GlobalKey<FormState>(),
  };
  String? _error;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  String _stepIcon(WizardStep s) => switch (s) {
        WizardStep.details => AppIcons.user,
        WizardStep.password => AppIcons.lock,
        WizardStep.verify => AppIcons.mail,
        WizardStep.university => AppIcons.cap,
        WizardStep.profile => AppIcons.camera,
        WizardStep.sellerDetails => AppIcons.store,
        WizardStep.verification => AppIcons.idCard,
      };

  (String, String?) _heading(WizardStep s) => switch (s) {
        WizardStep.details => widget.mode == WizardMode.social
            ? ('Finish your profile', 'Confirm a few details to start using UNI-SHOP.')
            : ('Create your account', 'Tell us who you are. It takes about two minutes.'),
        WizardStep.password => ('Create a password', 'Type it again to confirm.'),
        WizardStep.verify => ('Verify your email', null),
        WizardStep.university => ('Your university', 'We use this to show you items from your campus first.'),
        WizardStep.profile => ('Your profile', 'Add a photo and choose how you will use UNI-SHOP.'),
        WizardStep.sellerDetails => ('Set up your seller profile', 'Buyers see this on your listings. You keep your buyer access.'),
        WizardStep.verification => (
            'Verify your identity',
            'Optional. Verified sellers get a badge that builds trust with buyers.'
          ),
      };

  String get _nextLabel {
    final s = _c.step;
    if (s == WizardStep.verify) return _c.emailVerified ? 'Continue' : 'Verify code';
    if (s == WizardStep.verification) return _c.hasVerificationPhotos ? 'Submit for review' : 'Skip for now';
    if (_c.isLast) {
      return switch (widget.mode) {
        WizardMode.email => 'Create account',
        WizardMode.social => 'Finish',
        WizardMode.sellerUpgrade => 'Become a seller',
      };
    }
    return 'Next';
  }

  Future<void> _next() async {
    final step = _c.step;
    final formOk = _keys[step]?.currentState?.validate() ?? true;
    if (!formOk) {
      Haptic.error();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    _c.setBusy(true);
    try {
      final proceed = await _c.submitStep(step);
      if (!proceed) return;
      if (_c.isLast) {
        final warnings = await _c.finalize();
        if (!mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        Haptic.success();
        if (Navigator.of(context).canPop()) Navigator.of(context).popUntil((r) => r.isFirst);
        if (warnings.isNotEmpty) messenger.showSnackBar(SnackBar(content: Text(warnings.join(' '))));
      } else {
        Haptic.tap();
        _c.goNext();
      }
    } catch (e, st) {
      Haptic.error();
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'wizard_${step.name}');
    } finally {
      if (mounted) _c.setBusy(false);
    }
  }

  Widget _stepBody(WizardStep s) {
    final key = _keys[s]!;
    return switch (s) {
      WizardStep.details => DetailsStep(c: _c, formKey: key),
      WizardStep.password => PasswordStep(c: _c, formKey: key),
      WizardStep.verify => VerifyStep(c: _c, formKey: key),
      WizardStep.university => UniversityStep(c: _c, formKey: key),
      WizardStep.profile => ProfileStep(c: _c, formKey: key),
      WizardStep.sellerDetails => SellerDetailsStep(c: _c, formKey: key),
      WizardStep.verification => VerificationStep(c: _c, formKey: key),
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final step = _c.step;
    final (title, subtitle) = _heading(step);
    final total = _c.steps.length;
    final isSocial = widget.mode == WizardMode.social;
    final canLeave = _c.isFirst && !isSocial;

    return PopScope(
      canPop: canLeave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_c.isFirst && !_c.busy) _c.goBack();
      },
      child: AppScaffold(
        showBanner: false,
        body: SafeArea(
          child: Column(
            children: [
              ContentWidth(
                padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.xl, 0),
                child: Row(
                  children: [
                    if (_c.isFirst && isSocial)
                      const SizedBox(width: Space.lg)
                    else
                      IconButton(
                        tooltip: 'Back',
                        onPressed: _c.busy
                            ? null
                            : () => _c.isFirst ? Navigator.of(context).maybePop() : _c.goBack(),
                        icon: AppIcon(AppIcons.arrowLeft, color: p.ink),
                      ),
                    Expanded(
                      child: Semantics(
                        label: 'Step ${_c.index + 1} of $total',
                        child: Row(
                          children: [
                            for (var i = 0; i < total; i++) ...[
                              Expanded(
                                child: AnimatedContainer(
                                  duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: i <= _c.index ? p.accent : p.border,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                              if (i < total - 1) const SizedBox(width: Space.xs),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Text('${_c.index + 1}/$total', style: context.text.labelMedium?.copyWith(color: p.muted)),
                    if (isSocial) ...[
                      const SizedBox(width: Space.sm),
                      TextButton(onPressed: _c.busy ? null : session.signOut, child: const Text('Sign out')),
                    ],
                  ],
                ),
              ),
              const NetworkBanner(),
              Expanded(
                child: CenteredScroll(
                  child: ContentWidth(
                    child: AnimatedSwitcher(
                      duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween(begin: Offset(_c.forward ? 0.05 : -0.05, 0), end: Offset.zero).animate(anim),
                          child: child,
                        ),
                      ),
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...previous, if (current != null) current],
                      ),
                      child: Column(
                        key: ValueKey(step),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AuthIcon(_stepIcon(step)),
                          const SizedBox(height: Space.lg),
                          ScreenHeading(title, centered: true, subtitle: subtitle),
                          const SizedBox(height: Space.xl),
                          _stepBody(step),
                          if (_error != null) ...[
                            const SizedBox(height: Space.lg),
                            InlineNotice(_error!),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
                child: ContentWidth(
                  padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, Space.md),
                  child: Row(
                    children: [
                      if (!_c.isFirst) ...[
                        Expanded(
                          child: AppButton(
                            label: 'Back',
                            variant: AppButtonVariant.outlined,
                            onPressed: _c.busy ? null : _c.goBack,
                          ),
                        ),
                        const SizedBox(width: Space.md),
                      ],
                      Expanded(
                        flex: 2,
                        child: AppButton(
                          label: _nextLabel,
                          loading: _c.busy,
                          onPressed: _c.hasFlags ? null : _next,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
