import 'package:flutter/material.dart';

/// Spacing scale. Use these everywhere instead of raw numbers.
abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double huge = 48;
}

/// Radius scale shared by buttons, inputs, cards and sheets.
abstract final class Radii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static BorderRadius get rSm => BorderRadius.circular(sm);
  static BorderRadius get rMd => BorderRadius.circular(md);
  static BorderRadius get rLg => BorderRadius.circular(lg);
}

/// Brand colours taken from the UNI-SHOP logo.
abstract final class Brand {
  static const Color navy = Color(0xFF1E3550);
  static const Color orange = Color(0xFFFF7A00);
  static const Color orangeDeep = Color(0xFFB84A00);

  /// Blue double tick: the message was opened.
  static const Color readTick = Color(0xFF2F80ED);
}

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.ink,
    required this.muted,
    required this.primary,
    required this.onPrimary,
    required this.accent,
    required this.onAccent,
    required this.link,
    required this.error,
    required this.success,
  });

  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color ink;
  final Color muted;
  final Color primary;
  final Color onPrimary;
  final Color accent;
  final Color onAccent;
  final Color link;
  final Color error;
  final Color success;

  static const light = AppPalette(
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF2F4F7),
    border: Color(0xFFD5DBE3),
    ink: Color(0xFF142033),
    muted: Color(0xFF566376),
    primary: Brand.navy,
    onPrimary: Color(0xFFFFFFFF),
    accent: Brand.orange,
    onAccent: Brand.navy,
    link: Brand.orangeDeep,
    error: Color(0xFFB3261E),
    success: Color(0xFF1B7A46),
  );

  static const dark = AppPalette(
    bg: Color(0xFF0E1621),
    surface: Color(0xFF152030),
    surfaceAlt: Color(0xFF1B2A3D),
    border: Color(0xFF2C3D53),
    ink: Color(0xFFEEF2F7),
    muted: Color(0xFFA6B2C2),
    primary: Brand.orange,
    onPrimary: Brand.navy,
    accent: Brand.orange,
    onAccent: Brand.navy,
    link: Color(0xFFFF9A3D),
    error: Color(0xFFFF8A80),
    success: Color(0xFF5FD38D),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return t < 0.5 ? this : other;
  }
}

extension PaletteX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
  TextTheme get text => Theme.of(this).textTheme;
  bool get reduceMotion => MediaQuery.of(this).disableAnimations;
}
