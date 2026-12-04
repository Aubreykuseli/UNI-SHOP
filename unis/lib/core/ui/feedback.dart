import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../navigation/app_navigator.dart';
import '../theme/tokens.dart';
import 'icons.dart';
import 'toast.dart';

/// Light vibrations on the app. Browsers ignore them, so nothing is sent on the web.
abstract final class Haptic {
  /// A button or row was pressed.
  static void tap() {
    if (!kIsWeb) HapticFeedback.selectionClick();
  }

  /// A switch, chip or page dot changed.
  static void toggle() {
    if (!kIsWeb) HapticFeedback.lightImpact();
  }

  static void success() {
    if (!kIsWeb) HapticFeedback.mediumImpact();
  }

  static void error() {
    if (!kIsWeb) HapticFeedback.heavyImpact();
  }
}

/// The phone snack bar, built from [ToastStyle] so it follows the light or dark theme exactly like the website toast.
SnackBar _themedSnackBar(BuildContext context, String message, {required bool isError, String? actionLabel, VoidCallback? onAction}) {
  final style = ToastStyle.of(context, isError: isError);
  return SnackBar(
    behavior: SnackBarBehavior.floating,
    backgroundColor: style.background,
    elevation: 6,
    shape: RoundedRectangleBorder(borderRadius: Radii.rMd, side: BorderSide(color: style.border)),
    duration: Duration(seconds: isError ? 5 : 3),
    content: Row(
      children: [
        AppIcon(style.icon, size: 20, color: style.accent),
        const SizedBox(width: Space.md),
        Expanded(child: Text(message, style: context.text.bodyMedium?.copyWith(color: style.foreground, fontWeight: AppType.strong))),
      ],
    ),
    action: actionLabel == null
        ? null
        : SnackBarAction(label: actionLabel, textColor: style.foreground, onPressed: onAction ?? () {}),
  );
}

/// A short message that needs no screen context (after a page closed, from a push). On the website it slides in
/// at the top right; on phones and native apps it is the normal bottom snack bar.
void showAppMessage(String message, {bool isError = false, String? actionLabel, VoidCallback? onAction}) {
  if (kIsWeb) {
    AppToast.show(message, isError: isError, actionLabel: actionLabel, onAction: onAction);
    return;
  }
  final messenger = AppNavigator.messengerKey.currentState;
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(_themedSnackBar(messenger.context, message, isError: isError, actionLabel: actionLabel, onAction: onAction));
}

void showAppSnack(BuildContext context, String message, {bool isError = false}) {
  if (kIsWeb) {
    AppToast.show(message, isError: isError);
    isError ? Haptic.error() : Haptic.success();
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(_themedSnackBar(context, message, isError: isError));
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
