import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// The website is drawn at 90% of the app size. The whole web app is scaled once, at the root (see WebZoom),
/// so every card, button, icon, text and input shrinks together. kIsWeb is a compile-time constant.
const double kWebScale = kIsWeb ? 0.9 : 1.0;

/// Kept at 1.0: tokens are no longer scaled one by one, because WebZoom scales everything at once.
/// (Scaling both would shrink the website to 81%.)
const double kWebCompact = 1.0;

/// Spacing scale. Use these everywhere instead of raw numbers.
abstract final class Space {
  static const double xs = 4 * kWebCompact;
  static const double sm = 8 * kWebCompact;
  static const double md = 12 * kWebCompact;
  static const double lg = 16 * kWebCompact;
  static const double xl = 24 * kWebCompact;
  static const double xxl = 32 * kWebCompact;
  static const double huge = 48 * kWebCompact;
}

/// THE type scale. Every piece of text in the app and the website comes from one of these sizes, through the
/// theme text roles in app_theme.dart. Do not write a raw fontSize or fontWeight in a widget: pick the role.
///
///   display 32   page hero numbers and titles
///   headline 24  screen titles          (headlineMedium, headlineLarge)
///   headline 20  section titles         (headlineSmall)
///   title 18     card and sheet titles  (titleLarge)
///   title 16     list and card names    (titleMedium)
///   title 14     small headings, tabs   (titleSmall)
///   body 14      inputs, reading text   (bodyLarge)
///   body 14      secondary text         (bodyMedium)
///   caption 12   meta, helper, errors   (bodySmall)
///   label 14     buttons, tabs          (labelLarge)
///   label 12     chips, tags, badges    (labelMedium)
///   micro 11     counters on icons and photos only (labelSmall)
///
/// Weights: only 500 (regular), 700 (emphasis) and 800 (headings and buttons).
abstract final class AppType {
  static const double display = 32;
  static const double headlineL = 24;
  static const double headlineS = 20;
  static const double titleL = 18;
  static const double titleM = 16;
  static const double titleS = 14;
  /// Reading text and inputs: the same 14 as buttons, tabs and menus on the app and the website, so a form
  /// never mixes a bigger input with a smaller button.
  static const double bodyL = 14;
  static const double bodyM = 14;
  static const double caption = 12;
  /// Buttons, tabs, menu and navigation items: one size, so every control reads the same.
  static const double labelL = 14;
  static const double labelM = 12;
  static const double micro = 11;

  static const FontWeight regular = FontWeight.w500;
  static const FontWeight strong = FontWeight.w700;
  static const FontWeight heavy = FontWeight.w800;

  /// The one letter spacing used for small uppercase headings (section captions).
  static const double caps = 0.6;

  /// The logo wordmark sizes: top bars, footer and home use [brand]; About uses [brandLarge].
  static const double brand = 22;
  static const double brandLarge = 32;
}

/// Largest the system text size setting may scale text anywhere in the app. One value, applied once at the
/// root (see app.dart), so no screen scales text differently from another.
const double kMaxTextScale = 1.3;

extension TextStyleX on TextStyle {
  /// Emphasis weight (700) for a style that is regular by default.
  TextStyle get strong => copyWith(fontWeight: AppType.strong);

  /// Heading weight (800).
  TextStyle get heavy => copyWith(fontWeight: AppType.heavy);
}

/// THE icon scale. Icons sit next to text, so each size pairs with a text size:
///
///   sm 16  beside captions, chips, badges and counters (12 text)
///   md 20  beside buttons, tabs, menu rows, inputs and body text (14 text)
///   lg 24  icon-only buttons, app bars, the bottom bar
///   xl 32  cards, empty states and feature tiles
///
/// Anything bigger than 32 is decoration (auth screens, success marks) and keeps its own size.
/// [AppIcon] snaps every size to this scale, so a stray 15, 18 or 22 can never look off next to its label.
abstract final class AppIconSize {
  static const double sm = 16;
  static const double md = 20;
  static const double lg = 24;
  static const double xl = 32;

  static double snap(double size) {
    if (size > xl) return size;
    if (size <= 16) return sm;
    if (size <= 21) return md;
    if (size <= 26) return lg;
    return xl;
  }
}

/// Radius scale shared by buttons, inputs, cards and sheets.
abstract final class Radii {
  static const double sm = 8 * kWebCompact;
  static const double md = 12 * kWebCompact;
  static const double lg = 16 * kWebCompact;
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
