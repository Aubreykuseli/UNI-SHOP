import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'icons.dart';
import 'layout.dart' show AuthIcon;

/// Widest a website pop up modal may be. Kept narrow so pickers, confirmations and forms read like a dialog.
const double kModalMaxWidth = 440;

/// The one way to open a bottom sheet in the app. On phones and native apps it is a bottom sheet with the
/// centered drag handle, rounded top corners from the theme, inside the safe area. On the website every sheet
/// opens as a centered pop up modal instead, with a close button. Use this instead of calling
/// showModalBottomSheet directly so every sheet follows the same rule.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  if (kIsWeb) {
    return showDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      builder: (dialogContext) => _WebModal(closable: isDismissible, builder: builder),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    // Flutter's own drag handle reserves a 48 high tap target, which left a big empty band above every
    // sheet. AppSheetHandle is the same grip in 20.
    showDragHandle: false,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (enableDrag) const AppSheetHandle(),
        if (!enableDrag) const SizedBox(height: Space.lg),
        Flexible(child: Builder(builder: builder)),
      ],
    ),
  );
}

/// The small grip at the top of a bottom sheet: 36 wide, 4 high, 20 tall in all (10 above, 6 below).
class AppSheetHandle extends StatelessWidget {
  const AppSheetHandle({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Drag handle',
        excludeSemantics: true,
        child: SizedBox(
          height: 20,
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: context.palette.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ),
        ),
      );
}

/// The website's pop up modal: a centered card on a dimmed backdrop, readable width, never taller than the window.
class _WebModal extends StatelessWidget {
  const _WebModal({required this.builder, required this.closable});
  final WidgetBuilder builder;
  final bool closable;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final height = MediaQuery.sizeOf(context).height;
    return Dialog(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: Radii.rLg),
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xl),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: kModalMaxWidth, maxHeight: height * 0.92),
        child: Stack(
          children: [
            // The content keeps its own padding and scrolling. The keyboard inset is removed because the
            // dialog already moves with the keyboard. No bar is reserved above it: the close button floats
            // in the corner, so the top gap is only the content's own padding.
            Padding(
              padding: const EdgeInsets.only(top: Space.lg),
              child: MediaQuery.removeViewInsets(
                context: context,
                removeBottom: true,
                child: Builder(builder: builder),
              ),
            ),
            if (closable)
              Positioned(
                top: Space.xs,
                right: Space.xs,
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: AppIcon(AppIcons.x, size: 20, color: p.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The heading of a pop up. On the website it is centered with a large icon above, styled like the sign in and
/// onboarding icons. On phones it keeps the plain left aligned title.
class SheetHeading extends StatelessWidget {
  const SheetHeading({super.key, required this.title, this.message, this.icon, this.small = false});

  final String title;
  final String? message;
  final String? icon;

  /// Uses the smaller title size on phones (list pickers).
  final bool small;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final muted = context.palette.muted;
    final titleStyle = small && !kIsWeb ? t.titleLarge : t.headlineSmall;
    if (!kIsWeb) {
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: titleStyle),
        if (message != null) ...[const SizedBox(height: Space.sm), Text(message!, style: t.bodyLarge?.copyWith(color: muted))],
      ]);
    }
    return SizedBox(
      width: double.infinity,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[AuthIcon(icon!), const SizedBox(height: Space.md)],
        Text(title, textAlign: TextAlign.center, style: titleStyle),
        if (message != null) ...[const SizedBox(height: Space.sm), Text(message!, textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: muted))],
      ]),
    );
  }
}

/// The buttons at the bottom of a pop up. On the website they sit side by side, the secondary one on the left
/// and the main one on the right. On phones they stack, main one first.
class SheetActions extends StatelessWidget {
  const SheetActions({super.key, required this.primary, this.secondary});

  final Widget primary;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) {
    if (secondary == null) return primary;
    if (kIsWeb) {
      return Row(children: [
        Expanded(child: secondary!),
        const SizedBox(width: Space.md),
        Expanded(child: primary),
      ]);
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [primary, const SizedBox(height: Space.md), secondary!]);
  }
}
