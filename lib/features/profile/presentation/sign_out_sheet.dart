import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/sheets.dart';

/// Asks before signing out, then signs out. The root gate shows the sign in screen afterwards.
Future<void> confirmSignOut(BuildContext context) async {
  final ok = await showAppSheet<bool>(
    context: context,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetHeading(icon: AppIcons.logOut, title: 'Sign out?', message: 'You can sign back in any time. You will stop receiving push alerts on this phone.'),
            const SizedBox(height: Space.xl),
            SheetActions(
              primary: AppButton(label: 'Sign out', onPressed: () => Navigator.pop(c, true)),
              secondary: AppButton(label: 'Cancel', variant: AppButtonVariant.outlined, onPressed: () => Navigator.pop(c, false)),
            ),
          ],
        ),
      ),
    ),
  );
  if (ok == true) await session.signOut();
}
