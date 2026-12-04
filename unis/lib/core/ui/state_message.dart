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

  /// The one way every screen says "this could not load": same icon, wording and retry button everywhere.
  factory StateMessage.loadFailed({Key? key, required String what, required VoidCallback onRetry}) => StateMessage(
        key: key,
        icon: AppIcons.wifiOff,
        title: 'Could not load $what',
        message: 'Check your connection and try again.',
        actionLabel: 'Try again',
        onAction: onRetry,
      );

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
              AppIcon(icon, size: 56, color: p.primary, strokeWidth: 1.8),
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

/// Puts an empty or error state in the middle of the screen, scrollable so pull to refresh still works.
class ScrollableCenter extends StatelessWidget {
  const ScrollableCenter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(constraints: BoxConstraints(minHeight: box.maxHeight), child: Center(child: child)),
        ),
      );
}
