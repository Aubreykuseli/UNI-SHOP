import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/validators.dart';
import '../data/auth_repository.dart';
import 'auth_helpers.dart';
import 'forgot_password_screen.dart';
import 'registration/registration_controller.dart';
import 'registration/registration_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with PopOnSignIn<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _auth = locator<AuthRepository>();
  String _email = '';
  String _password = '';
  bool _busy = false;
  String? _error;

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

  Future<void> _social(OAuthProvider provider) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.signInWithOAuth(provider);
    } catch (e, st) {
      Haptic.error();
      if (mounted) setState(() => _error = 'We could not start that sign in. Try again or use your email.');
      reportError(e, st, where: 'oauth');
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
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: ContentWidth(
            child: AutofillGroup(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 48,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: canPop
                            ? IconButton(
                                tooltip: 'Close',
                                onPressed: () => Navigator.of(context).pop(),
                                icon: AppIcon(AppIcons.x, color: p.ink),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: Space.md),
                    const AuthLogo(),
                    const SizedBox(height: Space.xl),
                    const ScreenHeading(
                      'Welcome back',
                      centered: true,
                      subtitle: 'Sign in to message sellers, post items and manage your account.',
                    ),
                    const SizedBox(height: Space.xxl),
                    AppTextField(
                      label: 'Email',
                      icon: AppIcons.mail,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      validator: Validators.email,
                      onChanged: (v) => _email = v,
                      enabled: !_busy,
                    ),
                    const SizedBox(height: Space.lg),
                    AppTextField(
                      label: 'Password',
                      icon: AppIcons.lock,
                      obscure: true,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      validator: (v) => (v == null || v.isEmpty) ? 'Enter your password.' : null,
                      onChanged: (v) => _password = v,
                      onSubmitted: (_) => _signIn(),
                      enabled: !_busy,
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
                    AppButton(label: 'Sign in', onPressed: _signIn, loading: _busy),
                    const SizedBox(height: Space.xl),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.md),
                          child: Text('or continue with', style: context.text.bodySmall),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: Space.xl),
                    Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            label: 'Google',
                            variant: AppButtonVariant.outlined,
                            compact: true,
                            leading: const AppIcon(AppIcons.googleBrand, size: 20, brand: true),
                            onPressed: _busy ? null : () => _social(OAuthProvider.google),
                          ),
                        ),
                        const SizedBox(width: Space.md),
                        Expanded(
                          child: AppButton(
                            label: 'Facebook',
                            variant: AppButtonVariant.outlined,
                            compact: true,
                            leading: const AppIcon(AppIcons.facebookBrand, size: 20, brand: true),
                            onPressed: _busy ? null : () => _social(OAuthProvider.facebook),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.xl),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('New to UNI-SHOP?', style: context.text.bodyMedium?.copyWith(color: p.muted)),
                        TextButton(onPressed: _busy ? null : _openRegistration, child: const Text('Create account')),
                      ],
                    ),
                    if (!canPop)
                      Center(
                        child: TextButton(
                          onPressed: _busy ? null : session.enterGuest,
                          child: const Text('Browse as guest'),
                        ),
                      ),
                    const SizedBox(height: Space.xl),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
