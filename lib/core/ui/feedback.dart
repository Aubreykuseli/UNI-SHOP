import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';
import 'icons.dart';

abstract final class Haptic {
  static void tap() => HapticFeedback.selectionClick();
  static void toggle() => HapticFeedback.lightImpact();
  static void success() => HapticFeedback.mediumImpact();
  static void error() => HapticFeedback.heavyImpact();
}

void showAppSnack(BuildContext context, String message, {bool isError = false}) {
  final p = context.palette;
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Row(
        children: [
          AppIcon(isError ? AppIcons.alert : AppIcons.check, size: 20, color: isError ? p.error : p.success),
          const SizedBox(width: Space.md),
          Expanded(child: Text(message)),
        ],
      ),
      duration: Duration(seconds: isError ? 5 : 3),
    ),
  );
  isError ? Haptic.error() : Haptic.success();
}

/// Inline message box used for form level errors and notices.
class InlineNotice extends StatelessWidget {
  const InlineNotice(this.message, {super.key, this.isError = true});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = isError ? p.error : p.primary;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          borderRadius: Radii.rMd,
          border: Border.all(color: color, width: 1.2),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(isError ? AppIcons.alert : AppIcons.info, size: 20, color: color),
            const SizedBox(width: Space.md),
            Expanded(child: Text(message, style: context.text.bodyMedium)),
          ],
        ),
      ),
    );
  }
}
