import 'dart:async';

import '../../../../core/ui/network_banner.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../../../core/ui/auth_frame.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/icons.dart';
import '../../../../core/ui/layout.dart';
import '../../../../core/ui/motion.dart';
import '../../../../core/utils/errors.dart';
import '../../data/auth_repository.dart';
import '../../data/profile_repository.dart';
import 'registration_controller.dart';
import 'registration_widgets.dart';
import '../welcome_screen.dart';
import '../consent_text.dart';
import '../social_auth_buttons.dart';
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
    // Google sign up: begin with the Google photo (a no-op for every other kind of sign up).
    unawaited(_c.importGooglePhoto());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  String _stepIcon(WizardStep s) => switch (s) {
        WizardStep.details => AppIcons.user,
        WizardStep.about => AppIcons.phone,
        WizardStep.identity => AppIcons.idCard,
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
        WizardStep.about => ('Pick your path', 'Then add the phone number people can reach you on.'),
        WizardStep.identity => ('A little more about you', 'Pick your username and confirm two details.'),
        WizardStep.password => ('Create a password', 'Type it again to confirm.'),
        WizardStep.verify => ('Verify your email', null),
        WizardStep.university => ('Your university', 'We use this to show you items from your campus first.'),
        WizardStep.profile => ('Add your photo', 'A real face builds trust. You can always do this later.'),
        WizardStep.sellerDetails => ('Set up your seller profile', 'Buyers see this on your listings. You keep your buyer access.'),
        WizardStep.verification => (
            'Verify your identity',
            'Optional. Verified sellers get a badge, so buyers know a real student is behind each listing.'
          ),
      };

  /// The few labeled stages shown in the stepper (not one per screen).
  String _phaseOf(WizardStep s) {
    if (widget.mode == WizardMode.sellerUpgrade) return s == WizardStep.verification ? 'Verify' : 'Seller details';
    return switch (s) {
      WizardStep.details || WizardStep.about || WizardStep.identity || WizardStep.password || WizardStep.verify => 'Account',
      WizardStep.university => 'Campus',
      WizardStep.profile || WizardStep.sellerDetails || WizardStep.verification => 'Profile',
    };
  }

  List<String> get _phases {
    final out = <String>[];
    for (final s in _c.steps) {
      final label = _phaseOf(s);
      if (!out.contains(label)) out.add(label);
    }
    return out;
  }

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
        // The welcome screen is armed before the account is saved: saving flips the app from the sign up
        // screens to the home shell, and the shell then shows the welcome screen first.
        final celebrate = widget.mode != WizardMode.sellerUpgrade;
        if (celebrate) WelcomeController.instance.arm(name: _c.fullName, role: _c.role);
        final List<String> warnings;
        try {
          warnings = await _c.finalize();
        } catch (_) {
          WelcomeController.instance.clear();
          rethrow;
        }
        if (!mounted) return;
        Haptic.success();
        if (Navigator.of(context).canPop()) Navigator.of(context).popUntil((r) => r.isFirst);
        if (warnings.isNotEmpty) showAppMessage(warnings.join(' '));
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
      WizardStep.about => AboutStep(c: _c, formKey: key),
      WizardStep.identity => IdentityStep(c: _c, formKey: key),
      WizardStep.password => PasswordStep(c: _c, formKey: key),
      WizardStep.verify => VerifyStep(c: _c, formKey: key),
      WizardStep.university => UniversityStep(c: _c, formKey: key),
      WizardStep.profile => ProfileStep(c: _c, formKey: key, onSkip: _c.busy ? null : _next),
      WizardStep.sellerDetails => SellerDetailsStep(c: _c, formKey: key),
      WizardStep.verification => VerificationStep(c: _c, formKey: key),
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final step = _c.step;
    final (title, subtitle) = _heading(step);
    final isSocial = widget.mode == WizardMode.social;
    final canLeave = _c.isFirst && !isSocial;

    // On the website the buttons sit at the end of the page content instead of pinned to the bottom of the window.
    final actionBar = Container(
                // The website has no line above the buttons; the app keeps it where the bar is pinned to the bottom.
                decoration: kIsWeb ? null : BoxDecoration(border: Border(top: BorderSide(color: p.border))),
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
              );

    return PopScope(
      canPop: canLeave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_c.isFirst && !_c.busy) _c.goBack();
      },
      child: AppScaffold(
        showBanner: false,
        body: AuthFrame(
          headline: 'Join your campus marketplace.',
          subline: 'Create your account to message sellers, save items and post your own listings.',
          child: SafeArea(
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
                      child: Padding(
                        padding: const EdgeInsets.only(top: Space.xs),
                        child: Builder(builder: (context) {
                          final phases = _phases;
                          final current = phases.indexOf(_phaseOf(step)).clamp(0, phases.length - 1);
                          return WizardStepper(labels: phases, current: current);
                        }),
                      ),
                    ),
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
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ContentWidth(
                    child: AnimatedSwitcher(
                      duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 320),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween(begin: Offset(_c.forward ? 0.08 : -0.08, 0), end: Offset.zero).animate(anim),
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
                          // On short screens the icon is dropped so every page fits without scrolling.
                          if (MediaQuery.sizeOf(context).height >= 760) ...[
                            Staggered(index: 0, child: AuthIcon(_stepIcon(step))),
                            const SizedBox(height: Space.lg),
                          ],
                          Staggered(index: 1, child: ScreenHeading(title, centered: true, subtitle: subtitle)),
                          const SizedBox(height: Space.lg),
                          // First step of a new account: sign up with Google instead of typing everything.
                          if (step == WizardStep.details && widget.mode == WizardMode.email) ...[
                            SocialAuthButtons(
                              enabled: !_c.busy,
                              onError: (m) {
                                if (mounted) setState(() => _error = m);
                              },
                            ),
                            const SizedBox(height: Space.lg),
                            const AuthDivider('or sign up with email'),
                            const SizedBox(height: Space.lg),
                          ],
                          Staggered(index: 2, child: _stepBody(step)),
                          if (step == WizardStep.details && widget.mode == WizardMode.email) ...[
                            const SizedBox(height: Space.lg),
                            const Staggered(index: 3, child: ConsentText(lead: 'By creating an account')),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: Space.lg),
                            InlineNotice(_error!),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (kIsWeb) ...[const SizedBox(height: Space.xl), actionBar],
                  ]),
                ),
              ),
              if (!kIsWeb) actionBar,
            ],
          ),
          ),
        ),
      ),
    );
  }
}
