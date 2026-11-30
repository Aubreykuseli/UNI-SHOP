import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/buttons.dart';
import 'login_screen.dart';
import 'registration/registration_controller.dart';
import 'registration/registration_screen.dart';
import '../../../core/ui/sheets.dart';

/// Pops an auth screen once a session exists (for example after Google sign in
/// returns through the deep link). The root gate then shows the right screen.
mixin PopOnSignIn<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    session.addListener(_check);
  }

  void _check() {
    if (session.signedIn && mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  @override
  void dispose() {
    session.removeListener(_check);
    super.dispose();
  }
}

/// Gate for actions that need an account. Guests see a short sheet; returns
/// true when the person is signed in afterwards.
Future<bool> requireAuth(BuildContext context, {String reason = 'Sign in to continue.'}) async {
  if (session.signedIn) return true;
  await showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sign in to continue', style: sheetContext.text.headlineSmall),
            const SizedBox(height: Space.sm),
            Text(reason, style: sheetContext.text.bodyLarge?.copyWith(color: sheetContext.palette.muted)),
            const SizedBox(height: Space.xl),
            AppButton(
              label: 'Sign in',
              onPressed: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));
              },
            ),
            const SizedBox(height: Space.md),
            AppButton(
              label: 'Create account',
              variant: AppButtonVariant.outlined,
              onPressed: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.email)),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
  return session.signedIn;
}
