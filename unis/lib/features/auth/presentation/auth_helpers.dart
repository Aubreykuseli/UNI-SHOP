import 'package:flutter/material.dart';
import '../../../core/ui/icons.dart';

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
///
/// Sign in and Create account open full screen on the ROOT navigator. The page that asked (a listing, a profile)
/// lives in the website's content navigator, so pushing there would show the sign in screen inside that page,
/// under the top bar and between the sidebars.
Future<bool> requireAuth(BuildContext context, {String reason = 'Sign in to continue.'}) async {
  if (session.signedIn) return true;
  final root = Navigator.of(context, rootNavigator: true);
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
            SheetHeading(icon: AppIcons.lock, title: 'Sign in to continue', message: reason),
            const SizedBox(height: Space.xl),
            SheetActions(
              primary: AppButton(
                label: 'Sign in',
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  root.push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));
                },
              ),
              secondary: AppButton(
                label: 'Create account',
                variant: AppButtonVariant.outlined,
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  root.push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.email)));
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
  return session.signedIn;
}
