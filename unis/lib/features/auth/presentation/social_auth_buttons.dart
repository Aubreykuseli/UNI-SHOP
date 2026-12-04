import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/utils/errors.dart';
import '../data/auth_repository.dart';

/// The Google button, full width. (Facebook sign in was removed.) Used on both the sign in and the
/// sign up screens, on the app and on the website, so the two always look and behave the same.
///
/// Signing in with Google creates the account when it is new: the root gate then shows the
/// "finish your profile" steps, exactly as it did for Google before.
class SocialAuthButtons extends StatefulWidget {
  const SocialAuthButtons({super.key, this.enabled = true, this.onError, this.onBusyChanged});

  /// Set to false while the screen's own form is busy.
  final bool enabled;

  /// Called with a short message when a sign in could not be started.
  final ValueChanged<String>? onError;

  /// Lets the screen disable its own form while a social sign in is in progress.
  final ValueChanged<bool>? onBusyChanged;

  @override
  State<SocialAuthButtons> createState() => _SocialAuthButtonsState();
}

class _SocialAuthButtonsState extends State<SocialAuthButtons> {
  final _auth = locator<AuthRepository>();
  OAuthProvider? _busyWith;
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    session.addListener(_check);
  }

  @override
  void dispose() {
    session.removeListener(_check);
    super.dispose();
  }

  /// When the sign in comes back (deep link on the app, redirect on the website) close the auth screens
  /// and let the root gate take over. Only after a social button was used, so a normal email sign up that
  /// signs the person in half way through is never cut short.
  void _check() {
    if (_waiting && session.signedIn && mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  Future<void> _start(OAuthProvider provider) async {
    if (_busyWith != null) return;
    setState(() => _busyWith = provider);
    widget.onBusyChanged?.call(true);
    try {
      _waiting = true;
      await _auth.signInWithOAuth(provider);
    } catch (e, st) {
      _waiting = false;
      Haptic.error();
      widget.onError?.call('We could not start that sign in. Try again or use your email.');
      reportError(e, st, where: 'oauth');
    } finally {
      if (mounted) setState(() => _busyWith = null);
      widget.onBusyChanged?.call(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final idle = widget.enabled && _busyWith == null;
    return AppButton(
      label: 'Google',
      variant: AppButtonVariant.outlined,
      compact: true,
      loading: _busyWith == OAuthProvider.google,
      leading: const AppIcon(AppIcons.googleBrand, size: 20, brand: true),
      onPressed: idle ? () => _start(OAuthProvider.google) : null,
    );
  }
}

/// A thin line, a short label and another thin line ("or sign up with email").
class AuthDivider extends StatelessWidget {
  const AuthDivider(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          child: Text(label, style: context.text.bodySmall),
        ),
        const Expanded(child: Divider()),
      ],
    );
  }
}
