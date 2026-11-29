import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'feedback.dart';
import 'icons.dart';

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
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Widget? leading;
  final AppButtonVariant variant;
  final bool expand;

  /// Tighter side padding so two buttons fit side by side on narrow phones.
  final bool compact;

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
        ? SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.6, color: spinnerColor))
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: Space.sm + 2)],
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          );

    final tight = compact ? const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Space.md))) : null;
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
        height: variant == AppButtonVariant.text ? null : 52,
        child: button,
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
        ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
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
        child: primary
            ? FilledButton(onPressed: handler, style: style, child: child)
            : OutlinedButton(onPressed: handler, style: style, child: child),
      ),
    );
  }
}
