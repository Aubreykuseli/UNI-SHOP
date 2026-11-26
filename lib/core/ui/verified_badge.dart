import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'icons.dart';

/// Shown wherever a person appears: verified or not verified.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, required this.verified, this.compact = false});

  final bool verified;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = verified ? p.success : p.muted;
    final label = verified ? 'Verified' : 'Not verified';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(AppIcons.shieldCheck, size: compact ? 14 : 16, color: color),
          if (!compact) ...[
            const SizedBox(width: 4),
            Text(label, style: context.text.labelMedium?.copyWith(color: color, fontSize: 12.5)),
          ],
        ],
      ),
    );
  }
}
