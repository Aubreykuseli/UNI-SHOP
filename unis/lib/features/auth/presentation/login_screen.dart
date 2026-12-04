import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

import '../../../core/di/service_locator.dart';
import '../../../core/services/auth_memory.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/auth_frame.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/ui/motion.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/validators.dart';
import '../data/auth_repository.dart';
import 'auth_helpers.dart';
import 'consent_text.dart';
import 'forgot_password_screen.dart';
import 'registration/registration_controller.dart';
import 'registration/registration_screen.dart';
import 'social_auth_buttons.dart';
import '../../../core/ui/app_scaffold.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with PopOnSignIn<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _auth = locator<AuthRepository>();
  final _emailCtrl = TextEditingController();
  final _passwordFocus = FocusNode();
  String _email = '';
  String _password = '';
  bool _busy = false;
  String? _error;
  LastSignIn? _last;

  @override
  void initState() {
    super.initState();
    LastSignIn.read().then((v) {
      if (mounted) setState(() => _last = v);
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  /// "Continue as Amina": Google starts straight away; email fills the address and waits for the password.
  Future<void> _continueAs(LastSignIn last) async {
    if (last.method == 'email') {
      _emailCtrl.text = last.email ?? '';
      _email = last.email ?? '';
      _passwordFocus.requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.signInWithOAuth(OAuthProvider.google);
    } catch (e, st) {
      Haptic.error();
      if (mounted) setState(() => _error = 'We could not start that sign in. Try again or use your email.');
      reportError(e, st, where: 'continue_as');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgetLast() async {
    await LastSignIn.clear();
    if (mounted) setState(() => _last = null);
  }

  void _continueAsGuest() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(); // the website: the page behind is already the guest view
    } else {
      session.enterGuest();
    }
  }

  Future<void> _signIn() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.signIn(email: _email, password: _password);
      Haptic.success();
    } catch (e, st) {
      Haptic.error();
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'login');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openRegistration() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.email)));

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final canPop = Navigator.of(context).canPop();
    return AppScaffold(
      body: AuthFrame(
        headline: 'Welcome back to your campus marketplace.',
        subline: 'Pick up where you left off: your chats, saved items and listings are waiting.',
        child: SafeArea(
        child: Stack(children: [
          if (canPop)
            Positioned(
              top: 0,
              left: Space.xs,
              child: IconButton(tooltip: 'Close', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.x, color: p.ink)),
            ),
          CenteredScroll(
          child: ContentWidth(
            child: AutofillGroup(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Staggered(index: 0, child: const AuthIcon(AppIcons.lock)),
                    const SizedBox(height: Space.xl),
                    Staggered(
                      index: 1,
                      child: const ScreenHeading(
                        'Welcome back',
                        centered: true,
                        subtitle: 'Sign in to message sellers, post items and manage your account.',
                      ),
                    ),
                    const SizedBox(height: Space.xl),
                    if (_last != null) ...[
                      Staggered(index: 2, child: _ContinueAsCard(last: _last!, busy: _busy, onTap: () => _continueAs(_last!), onNotYou: _forgetLast)),
                      const SizedBox(height: Space.xl),
                    ] else
                      const SizedBox(height: Space.sm),
                    Staggered(
                      index: 3,
                      child: AppTextField(
                        label: 'Email',
                        icon: AppIcons.mail,
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        validator: Validators.email,
                        onChanged: (v) => _email = v,
                        enabled: !_busy,
                      ),
                    ),
                    const SizedBox(height: Space.lg),
                    Staggered(
                      index: 4,
                      child: AppTextField(
                        label: 'Password',
                        icon: AppIcons.lock,
                        focusNode: _passwordFocus,
                        obscure: true,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        validator: (v) => (v == null || v.isEmpty) ? '' : null,
                        onChanged: (v) => _password = v,
                        onSubmitted: (_) => _signIn(),
                        enabled: !_busy,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context)
                                .push(MaterialPageRoute<void>(builder: (_) => const ForgotPasswordScreen())),
                        child: const Text('Forgot password?'),
                      ),
                    ),
                    if (_error != null) ...[
                      InlineNotice(_error!),
                      const SizedBox(height: Space.lg),
                    ],
                    Staggered(index: 5, child: AppButton(label: 'Sign in', onPressed: _signIn, loading: _busy)),
                    const SizedBox(height: Space.xl),
                    Staggered(index: 6, child: const AuthDivider('or continue with')),
                    const SizedBox(height: Space.xl),
                    Staggered(
                      index: 7,
                      child: SocialAuthButtons(
                        enabled: !_busy,
                        onError: (m) {
                          if (mounted) setState(() => _error = m);
                        },
                      ),
                    ),
                    const SizedBox(height: Space.lg),
                    Staggered(index: 8, child: const ConsentText()),
                    const SizedBox(height: Space.lg),
                    Staggered(
                      index: 9,
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('New to UNI-SHOP?', style: context.text.bodyMedium?.copyWith(color: p.muted)),
                          TextButton(onPressed: _busy ? null : _openRegistration, child: const Text('Create account')),
                        ],
                      ),
                    ),
                    Staggered(
                      index: 10,
                      child: Center(
                        child: TextButton(onPressed: _busy ? null : _continueAsGuest, child: const Text('Continue as guest')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ]),
      ),
      ),
    );
  }
}

/// The "Continue as Amina" shortcut: remembers how the person signed in last (Google, Facebook or email).
class _ContinueAsCard extends StatelessWidget {
  const _ContinueAsCard({required this.last, required this.busy, required this.onTap, required this.onNotYou});

  final LastSignIn last;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onNotYou;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final initial = last.firstName.isEmpty ? '?' : last.firstName.characters.first.toUpperCase();
    final how = last.method == 'email' ? 'Last time you used email. Tap to fill it in.' : 'Last time you used ${last.methodLabel}.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: 'Continue as ${last.firstName}. $how',
          excludeSemantics: true,
          child: PressScale(
            enabled: !busy,
            child: Material(
              color: p.surface,
              shape: RoundedRectangleBorder(borderRadius: Radii.rLg, side: BorderSide(color: p.border)),
              child: InkWell(
                borderRadius: Radii.rLg,
                onTap: busy
                    ? null
                    : () {
                        Haptic.tap();
                        onTap();
                      },
                child: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: p.primary.withAlpha(28)),
                        child: Text(initial, style: t.titleMedium?.copyWith(color: p.primary, fontWeight: AppType.heavy)),
                      ),
                      const SizedBox(width: Space.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Continue as ${last.firstName}', style: t.titleMedium?.copyWith(fontWeight: AppType.heavy), maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 2),
                            Text(how, style: t.bodySmall?.copyWith(color: p.muted)),
                          ],
                        ),
                      ),
                      AppIcon(AppIcons.chevronRight, size: 20, color: p.muted),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: busy ? null : onNotYou, child: Text('Not ${last.firstName}?')),
        ),
      ],
    );
  }
}
