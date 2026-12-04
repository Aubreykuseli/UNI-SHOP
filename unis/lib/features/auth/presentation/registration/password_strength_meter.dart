import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/validators.dart';

class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({super.key, required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final score = Validators.passwordStrength(password);
    const labels = ['', 'Weak', 'Fair', 'Good', 'Strong'];
    final colors = [p.border, p.error, Brand.orange, p.success, p.success];
    return Semantics(
      label: 'Password strength: ${labels[score].isEmpty ? 'none' : labels[score]}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                Expanded(
                  child: AnimatedContainer(
                    duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < score ? colors[score] : p.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                if (i < 3) const SizedBox(width: Space.xs),
              ],
              const SizedBox(width: Space.md),
              SizedBox(
                width: 52,
                child: Text(labels[score], style: context.text.bodySmall?.copyWith(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
