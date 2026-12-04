import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// THE loading spinner. Every spinner in the app and the website comes from here, so the size, the stroke
/// and the colour never differ from screen to screen. Sizes follow the icon scale (16, 20, 24, 32) and the
/// stroke is derived from the size, so a spinner always looks like it belongs next to an icon of that size.
///
///   AppSpinner.sm   16  beside captions and chips
///   AppSpinner.md   20  inside buttons, beside body text (default for inline use)
///   AppSpinner.lg   24  icon-only buttons and list footers
///   AppSpinner.xl   32  whole-screen and whole-section loading (default)
///
/// Do not use CircularProgressIndicator directly: test/spinner_guard_test.dart fails if you do.
class AppSpinner extends StatelessWidget {
  const AppSpinner({super.key, this.size = AppIconSize.xl, this.color, this.trackColor, this.value});

  /// Inline spinner, 20.
  const AppSpinner.inline({super.key, this.color, this.trackColor, this.value}) : size = AppIconSize.md;

  /// Small spinner, 16.
  const AppSpinner.small({super.key, this.color, this.trackColor, this.value}) : size = AppIconSize.sm;

  /// Spinner for the middle of a screen or section, 32, centred.
  const AppSpinner.page({super.key, this.color, this.trackColor, this.value}) : size = AppIconSize.xl;

  /// Snapped to the icon scale.
  final double size;
  final Color? color;
  final Color? trackColor;

  /// Null spins forever; 0..1 shows progress (uploads).
  final double? value;

  /// Stroke width for a size: thicker as the spinner grows, never thinner than 2.
  static double strokeFor(double size) => (size / 8).clamp(2.0, 4.0).toDouble();

  @override
  Widget build(BuildContext context) {
    final s = AppIconSize.snap(size);
    return Semantics(
      label: 'Loading',
      excludeSemantics: true,
      child: SizedBox(
        width: s,
        height: s,
        child: CircularProgressIndicator(strokeWidth: strokeFor(s), color: color, backgroundColor: trackColor, value: value),
      ),
    );
  }
}

/// A spinner centred in the space it is given (a screen body, a section, a list footer).
class AppSpinnerCenter extends StatelessWidget {
  const AppSpinnerCenter({super.key, this.padding = EdgeInsets.zero, this.size = AppIconSize.xl});

  final EdgeInsetsGeometry padding;
  final double size;

  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: padding, child: AppSpinner(size: size)));
}
