import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/icons.dart';
import 'billing_screen.dart';

/// Shown wherever posting is blocked or listings are hidden because the trial or plan ended.
class RenewPrompt extends StatelessWidget {
  const RenewPrompt({super.key, this.title = 'Your plan has ended', this.message = 'Your listings are hidden from other students and you cannot post until you renew.'});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.accent, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          AppIcon(AppIcons.card, size: 24, color: p.link),
          const SizedBox(width: Space.md),
          Expanded(child: Text(title, style: context.text.titleMedium)),
        ]),
        const SizedBox(height: Space.sm),
        Text(message, style: context.text.bodyMedium),
        const SizedBox(height: Space.lg),
        AppButton(
          label: 'Renew now',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BillingScreen())),
        ),
      ]),
    );
  }
}
