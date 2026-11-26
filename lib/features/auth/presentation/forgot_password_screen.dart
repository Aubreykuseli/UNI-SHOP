import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/ui/otp_field.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/validators.dart';
import '../data/auth_repository.dart';
import 'registration/password_strength_meter.dart';

/// Two steps: ask for the email, then enter the 6-digit code with a new password.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailForm = GlobalKey<FormState>();
  final _resetForm = GlobalKey<FormState>();
  final _auth = locator<AuthRepository>();

  bool _codeSent = false;
  bool _busy = false;
  String _email = '';
  String _code = '';
  String _password = '';
  String? _proof;
  String? _error;
  int _cooldown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = AppConfig.resendCooldownSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  Future<void> _sendCode() async {
    if (!_codeSent && !(_emailForm.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _auth.sendCode(_email, CodePurpose.reset);
      if (!mounted) return;
      setState(() => _codeSent = true);
      _startCooldown();
    } catch (e, st) {
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'reset_send');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (!(_resetForm.currentState?.validate() ?? false)) return;
    if (_proof == null && _code.length != AppConfig.codeLength) {
      setState(() => _error = 'Enter the 6-digit code from your email.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _proof ??= await _auth.verifyCode(_email, CodePurpose.reset, _code);
      await _auth.resetPassword(email: _email, proof: _proof!, newPassword: _password);
      await _auth.signIn(email: _email, password: _password);
      if (!mounted) return;
      Haptic.success();
      Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e, st) {
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'reset');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: AppIcon(AppIcons.arrowLeft, color: p.ink),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: ContentWidth(
            child: _codeSent ? _buildReset(context) : _buildEmail(context),
          ),
        ),
      ),
    );
  }

  Widget _buildEmail(BuildContext context) {
    return Form(
      key: _emailForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Space.md),
          const AuthLogo(),
          const SizedBox(height: Space.xl),
          const ScreenHeading('Reset your password', centered: true, subtitle: 'Enter your account email and we will send a 6-digit code.'),
          const SizedBox(height: Space.xxl),
          AppTextField(
            label: 'Email',
            icon: AppIcons.mail,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            validator: Validators.email,
            onChanged: (v) => _email = v.trim(),
            onSubmitted: (_) => _sendCode(),
          ),
          const SizedBox(height: Space.xl),
          if (_error != null) ...[InlineNotice(_error!), const SizedBox(height: Space.lg)],
          AppButton(label: 'Send code', onPressed: _sendCode, loading: _busy),
        ],
      ),
    );
  }

  Widget _buildReset(BuildContext context) {
    return Form(
      key: _resetForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Space.md),
          const AuthLogo(),
          const SizedBox(height: Space.xl),
          ScreenHeading(
            'Enter the code',
            centered: true,
            subtitle: 'If an account exists for $_email, a 6-digit code is on its way. It expires in 10 minutes.',
          ),
          const SizedBox(height: Space.xxl),
          OtpField(onChanged: (v) => _code = v, enabled: !_busy && _proof == null),
          const SizedBox(height: Space.sm),
          Align(
            alignment: Alignment.center,
            child: TextButton(
              onPressed: (_cooldown > 0 || _busy) ? null : _sendCode,
              child: Text(_cooldown > 0 ? 'Resend code in ${_cooldown}s' : 'Resend code'),
            ),
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'New password',
            icon: AppIcons.lock,
            obscure: true,
            textInputAction: TextInputAction.next,
            validator: Validators.password,
            onChanged: (v) => setState(() => _password = v),
          ),
          const SizedBox(height: Space.sm),
          PasswordStrengthMeter(password: _password),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Confirm new password',
            icon: AppIcons.lock,
            obscure: true,
            textInputAction: TextInputAction.done,
            validator: (v) => Validators.confirmPassword(v, _password),
            onChanged: (_) {},
            onSubmitted: (_) => _reset(),
          ),
          const SizedBox(height: Space.xl),
          if (_error != null) ...[InlineNotice(_error!), const SizedBox(height: Space.lg)],
          AppButton(label: 'Update password', onPressed: _reset, loading: _busy),
          const SizedBox(height: Space.xl),
        ],
      ),
    );
  }
}
