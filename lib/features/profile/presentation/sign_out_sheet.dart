import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/buttons.dart';

/// Asks before signing out, then signs out. The root gate shows the sign in screen afterwards.
Future<void> confirmSignOut(BuildContext context) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Log out?', style: c.text.headlineSmall),
            const SizedBox(height: Space.sm),
            Text('You can sign back in any time. You will stop receiving push alerts on this phone.', style: c.text.bodyLarge?.copyWith(color: c.palette.muted)),
            const SizedBox(height: Space.xl),
            AppButton(label: 'Log out', onPressed: () => Navigator.pop(c, true)),
            const SizedBox(height: Space.md),
            AppButton(label: 'Cancel', variant: AppButtonVariant.outlined, onPressed: () => Navigator.pop(c, false)),
          ],
        ),
      ),
    ),
  );
  if (ok == true) await session.signOut();
}
