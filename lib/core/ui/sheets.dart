import 'package:flutter/material.dart';

/// The one way to open a bottom sheet in the app. Every sheet gets the centered drag handle at the
/// top, rounded top corners from the theme, and stays inside the safe area. Use this instead of
/// calling showModalBottomSheet directly so no sheet ever ships without the handle.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    builder: builder,
  );
}
