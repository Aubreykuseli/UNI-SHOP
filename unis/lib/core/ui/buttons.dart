import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'feedback.dart';
import 'icons.dart';
import 'motion.dart';
import 'app_spinner.dart';

enum AppButtonVariant { primary, outlined, text }

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.leading,
    this.variant = AppButtonVariant.primary,
    this.expand = true,
    this.compact = false,
    this.height,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Widget? leading;
  final AppButtonVariant variant;
  final bool expand;

  /// Tighter side padding so two buttons fit side by side on narrow phones.
  final bool compact;

  /// Overrides the standard 52 height, for bars that need a shorter row of controls (the web top bar).
  final double? height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final VoidCallback? handler = onPressed == null
        ? null
        : loading
            ? () {}
            : () {
                Haptic.tap();
                onPressed!();
              };

    final spinnerColor = variant == AppButtonVariant.primary ? p.onAccent : p.ink;
    final child = loading
        ? AppSpinner(size: 22, color: spinnerColor)
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: Space.sm + 2)],
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          );

    final tight = (compact || height != null)
        ? ButtonStyle(
            padding: compact ? const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Space.md)) : null,
            minimumSize: height != null ? WidgetStatePropertyAll(Size(0, height!)) : null,
          )
        : null;
    final button = switch (variant) {
      AppButtonVariant.primary => FilledButton(onPressed: handler, style: tight, child: child),
      AppButtonVariant.outlined => OutlinedButton(onPressed: handler, style: tight, child: child),
      AppButtonVariant.text => TextButton(onPressed: handler, style: tight, child: child),
    };

    return Semantics(
      button: true,
      enabled: handler != null,
      label: loading ? '$label, loading' : label,
      excludeSemantics: true,
      onTap: handler,
      child: SizedBox(
        width: expand ? double.infinity : null,
        height: height ?? (variant == AppButtonVariant.text ? null : 52),
        // Press feedback: the button sinks a little while it is held. Text buttons stay flat.
        child: variant == AppButtonVariant.text ? button : PressScale(enabled: handler != null, child: button),
      ),
    );
  }
}

/// Square button with only an icon, the same height as [AppButton] (52). Always has a text label for
/// screen readers and a tooltip. Shows a spinner while [loading].
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.variant = AppButtonVariant.outlined,
  });

  final String icon;

  /// What the button does, for screen readers and the tooltip ("Chat on WhatsApp").
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final AppButtonVariant variant;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final primary = variant == AppButtonVariant.primary;
    final fg = onPressed == null ? p.muted : (primary ? p.onAccent : p.ink);
    final VoidCallback? handler = onPressed == null
        ? null
        : loading
            ? () {}
            : () {
                Haptic.tap();
                onPressed!();
              };
    final child = loading
        ? AppSpinner(size: 22, color: fg)
        : AppIcon(icon, size: 24, color: fg);
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(52, 52)),
      fixedSize: const WidgetStatePropertyAll(Size(52, 52)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    );
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: PressScale(
          enabled: handler != null,
          child: primary
              ? FilledButton(onPressed: handler, style: style, child: child)
              : OutlinedButton(onPressed: handler, style: style, child: child),
        ),
      ),
    );
  }
}
