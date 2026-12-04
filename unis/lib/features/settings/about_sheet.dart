import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/powered_by.dart';
import '../../core/ui/sheets.dart';

const String appVersion = '0.1.0';

/// About UNI-SHOP: logo, one line about the app, version and the developer credit.
Future<void> showAboutSheet(BuildContext context) => showAppSheet<void>(
      context: context,
      builder: (_) => const SafeArea(child: AboutSheet()),
    );

class AboutSheet extends StatelessWidget {
  const AboutSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BrandLockup(markHeight: 56, fontSize: AppType.brandLarge, stacked: true),
          const SizedBox(height: Space.md),
          Text(
            'The student marketplace for Malawian colleges and universities.',
            textAlign: TextAlign.center,
            style: context.text.bodyLarge?.copyWith(color: context.palette.muted),
          ),
          const SizedBox(height: Space.sm),
          Text('Version $appVersion', style: context.text.bodySmall),
          const SizedBox(height: Space.lg),
          const PoweredBy(),
          const PoweredBySocial(),
        ],
      ),
    );
  }
}
