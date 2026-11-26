import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tokens.dart';

/// Nunito: its rounded terminals echo the rounded bars and letterforms of the logo.
ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final p = dark ? AppPalette.dark : AppPalette.light;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: p.primary,
    onPrimary: p.onPrimary,
    secondary: p.accent,
    onSecondary: p.onAccent,
    error: p.error,
    onError: dark ? Brand.navy : Colors.white,
    surface: p.surface,
    onSurface: p.ink,
    outline: p.border,
    outlineVariant: p.border,
    surfaceContainerHighest: p.surfaceAlt,
    onSurfaceVariant: p.muted,
  );

  final base = ThemeData(brightness: brightness, useMaterial3: true);
  final textTheme = GoogleFonts.nunitoTextTheme(base.textTheme)
      .apply(bodyColor: p.ink, displayColor: p.ink)
      .copyWith(
        displaySmall: GoogleFonts.nunito(fontSize: 32, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: p.ink),
        headlineMedium: GoogleFonts.nunito(fontSize: 26, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: p.ink),
        headlineSmall: GoogleFonts.nunito(fontSize: 22, height: 1.25, fontWeight: FontWeight.w800, color: p.ink),
        titleLarge: GoogleFonts.nunito(fontSize: 18, height: 1.3, fontWeight: FontWeight.w800, color: p.ink),
        titleMedium: GoogleFonts.nunito(fontSize: 16, height: 1.3, fontWeight: FontWeight.w700, color: p.ink),
        bodyLarge: GoogleFonts.nunito(fontSize: 16, height: 1.45, fontWeight: FontWeight.w500, color: p.ink),
        bodyMedium: GoogleFonts.nunito(fontSize: 14, height: 1.45, fontWeight: FontWeight.w500, color: p.ink),
        bodySmall: GoogleFonts.nunito(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w500, color: p.muted),
        labelLarge: GoogleFonts.nunito(fontSize: 15, height: 1.2, fontWeight: FontWeight.w800, color: p.ink),
        labelMedium: GoogleFonts.nunito(fontSize: 13, height: 1.2, fontWeight: FontWeight.w700, color: p.ink),
      );

  final shape = RoundedRectangleBorder(borderRadius: Radii.rMd);
  const minButton = Size(64, 52);

  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: Radii.rMd, borderSide: BorderSide(color: c, width: w));

  return base.copyWith(
    extensions: [p],
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: InkRipple.splashFactory,
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        disabledBackgroundColor: p.border,
        disabledForegroundColor: p.muted,
        minimumSize: minButton,
        shape: shape,
        elevation: 0,
        textStyle: textTheme.labelLarge,
      ).copyWith(
        overlayColor: WidgetStatePropertyAll(p.onAccent.withOpacity(0.14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        disabledForegroundColor: p.muted,
        minimumSize: minButton,
        shape: shape,
        side: BorderSide(color: p.border, width: 1.5),
        textStyle: textTheme.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.link,
        minimumSize: const Size(48, 48),
        shape: shape,
        textStyle: textTheme.labelLarge,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: p.ink),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 16),
      labelStyle: textTheme.bodyLarge?.copyWith(color: p.muted),
      floatingLabelStyle: textTheme.labelMedium?.copyWith(color: p.primary),
      hintStyle: textTheme.bodyLarge?.copyWith(color: p.muted),
      helperStyle: textTheme.bodySmall,
      errorStyle: textTheme.bodySmall?.copyWith(color: p.error, fontWeight: FontWeight.w700),
      errorMaxLines: 3,
      border: border(p.border),
      enabledBorder: border(p.border),
      focusedBorder: border(p.primary, 2),
      errorBorder: border(p.error),
      focusedErrorBorder: border(p.error, 2),
      disabledBorder: border(p.border.withOpacity(0.5)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 66,
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      // No pill behind the active item: the active state is shown by colour and weight only.
      indicatorColor: Colors.transparent,
      indicatorShape: const RoundedRectangleBorder(),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final on = states.contains(WidgetState.selected);
        return textTheme.labelMedium?.copyWith(
          color: on ? p.link : p.muted,
          fontWeight: on ? FontWeight.w800 : FontWeight.w600,
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.surface,
      indicatorColor: Colors.transparent,
      selectedLabelTextStyle: textTheme.labelMedium?.copyWith(color: p.link, fontWeight: FontWeight.w800),
      unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(color: p.muted),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.ink,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: p.bg, fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: Radii.rMd),
      elevation: 0,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent),
  );
}

class ThemeController extends ChangeNotifier {
  ThemeController(this._prefs) {
    final saved = _prefs.getString(_key);
    _mode = ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.system);
  }

  static const _key = 'theme_mode';
  final SharedPreferences _prefs;
  late ThemeMode _mode;

  ThemeMode get mode => _mode;

  bool isDark(BuildContext context) =>
      _mode == ThemeMode.dark || (_mode == ThemeMode.system && MediaQuery.platformBrightnessOf(context) == Brightness.dark);

  Future<void> setMode(ThemeMode mode) async {
    _mode = mode;
    notifyListeners();
    await _prefs.setString(_key, mode.name);
  }

  Future<void> toggle(BuildContext context) => setMode(isDark(context) ? ThemeMode.light : ThemeMode.dark);
}
