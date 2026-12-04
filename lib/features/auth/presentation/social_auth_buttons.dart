import 'dart:async';

import 'package:flutter/material.dart';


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

class _SocialAuthButtonsState extends State<SocialAuthButtons> with WidgetsBindingObserver {
  final _auth = locator<AuthRepository>();
  bool _busy = false;
  bool _waiting = false;
  Timer? _giveUp;
  StreamSubscription<Object>? _errors;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    session.addListener(_check);
    _errors = session.authErrors.listen((e) {
      if (!_waiting || !mounted) return;
      _stopWaiting();
      Haptic.error();
      widget.onError?.call(friendlyMessage(e));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    session.removeListener(_check);
    _errors?.cancel();
    _giveUp?.cancel();
    super.dispose();
  }

  /// Back from the browser without a session: the person closed the tab or cancelled. Give the button back
  /// after a short pause (the session can still be arriving through the deep link at this moment).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waiting) {
      _giveUp?.cancel();
      _giveUp = Timer(const Duration(seconds: 4), () {
        if (mounted && !session.signedIn) _stopWaiting();
      });
    }
  }

  void _stopWaiting() {
    _waiting = false;
    _giveUp?.cancel();
    if (mounted) setState(() => _busy = false);
    widget.onBusyChanged?.call(false);
  }

  /// When the sign in comes back (native sheet, deep link on the app, redirect on the website) close the auth
  /// screens and let the root gate take over. Only after the Google button was used, so a normal email sign up
  /// that signs the person in half way through is never cut short.
  void _check() {
    if (_waiting && session.signedIn && mounted) {
      _waiting = false;
      _giveUp?.cancel();
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    widget.onBusyChanged?.call(true);
    try {
      _waiting = true;
      final outcome = await _auth.signInWithGoogle();
      switch (outcome) {
        case GoogleOutcome.signedIn:
          // The session is set. Wait for the profile to load, then _check closes the screens.
          _check();
          if (mounted && !session.signedIn) _stopWaiting();
        case GoogleOutcome.cancelled:
          _stopWaiting();
        case GoogleOutcome.redirected:
          // The browser is open. Keep the spinner until the person comes back (see didChangeAppLifecycleState).
          _giveUp?.cancel();
          _giveUp = Timer(const Duration(minutes: 3), () {
            if (mounted && !session.signedIn) _stopWaiting();
          });
      }
    } catch (e, st) {
      _stopWaiting();
      Haptic.error();
      widget.onError?.call(friendlyMessage(e));
      reportError(e, st, where: 'google_sign_in');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppButton(
      label: 'Google',
      variant: AppButtonVariant.outlined,
      compact: true,
      loading: _busy,
      leading: const AppIcon(AppIcons.googleBrand, size: 20, brand: true),
      onPressed: widget.enabled && !_busy ? _start : null,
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
