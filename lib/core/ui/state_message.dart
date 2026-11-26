import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'buttons.dart';
import 'icons.dart';

/// Empty, error and info states: explains what happened and what to do next.
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 64,
                width: 64,
                decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: Radii.rLg),
                alignment: Alignment.center,
                child: AppIcon(icon, size: 28, color: p.primary),
              ),
              const SizedBox(height: Space.lg),
              Text(title, style: context.text.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: Space.sm),
              Text(message, style: context.text.bodyMedium?.copyWith(color: p.muted), textAlign: TextAlign.center),
              if (actionLabel != null) ...[
                const SizedBox(height: Space.xl),
                AppButton(label: actionLabel!, onPressed: onAction, expand: false),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
