import 'package:flutter/foundation.dart' show kIsWeb;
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
  TextStyle role(double size, double height, FontWeight weight, [Color? color]) =>
      GoogleFonts.nunito(fontSize: size, height: height, fontWeight: weight, letterSpacing: 0, color: color ?? p.ink);

  // Every one of the 15 Material roles is defined, so no widget can fall back to a default size.
  final textTheme = base.textTheme.copyWith(
    displayLarge: role(AppType.display, 1.15, AppType.heavy),
    displayMedium: role(AppType.display, 1.15, AppType.heavy),
    displaySmall: role(AppType.display, 1.15, AppType.heavy),
    headlineLarge: role(AppType.headlineL, 1.2, AppType.heavy),
    headlineMedium: role(AppType.headlineL, 1.2, AppType.heavy),
    headlineSmall: role(AppType.headlineS, 1.25, AppType.heavy),
    titleLarge: role(AppType.titleL, 1.3, AppType.heavy),
    titleMedium: role(AppType.titleM, 1.3, AppType.strong),
    titleSmall: role(AppType.titleS, 1.3, AppType.strong),
    bodyLarge: role(AppType.bodyL, 1.45, AppType.regular),
    bodyMedium: role(AppType.bodyM, 1.45, AppType.regular),
    bodySmall: role(AppType.caption, 1.4, AppType.regular, p.muted),
    labelLarge: role(AppType.labelL, 1.2, AppType.heavy),
    labelMedium: role(AppType.labelM, 1.2, AppType.strong),
    labelSmall: role(AppType.micro, 1.2, AppType.strong),
  );

  final shape = RoundedRectangleBorder(borderRadius: Radii.rMd);
  const minButton = Size(64, 52 * kWebCompact);

  // Fields: a soft tinted fill, softer corners and an orange focus ring, the same on every form in the app and site.
  final fieldRadius = BorderRadius.circular(14 * kWebCompact);
  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: fieldRadius, borderSide: BorderSide(color: c, width: w));

  return base.copyWith(
    extensions: [p],
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    materialTapTargetSize: kIsWeb ? MaterialTapTargetSize.shrinkWrap : MaterialTapTargetSize.padded,
    visualDensity: kIsWeb ? VisualDensity.compact : VisualDensity.standard,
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
    // Icons Flutter draws itself (date picker arrows, dropdown and menu arrows, back and close buttons)
    // follow the icon scale too: 24 for icon-only buttons, 20 beside text. No widget falls back to a default.
    iconTheme: IconThemeData(size: AppIconSize.lg, color: p.ink),
    primaryIconTheme: IconThemeData(size: AppIconSize.lg, color: p.ink),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48), iconSize: AppIconSize.lg, foregroundColor: p.ink),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.ink,
      titleTextStyle: textTheme.titleMedium,
      subtitleTextStyle: textTheme.bodySmall,
      leadingAndTrailingTextStyle: textTheme.bodyMedium,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surfaceAlt,
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 16),
      labelStyle: textTheme.bodyLarge?.copyWith(color: p.muted),
      floatingLabelStyle: textTheme.labelMedium?.copyWith(color: p.primary),
      hintStyle: textTheme.bodyLarge?.copyWith(color: p.muted),
      helperStyle: textTheme.bodySmall,
      errorStyle: textTheme.bodySmall?.copyWith(color: p.error, fontWeight: AppType.strong),
      errorMaxLines: 3,
      border: border(p.border),
      enabledBorder: border(p.border),
      focusedBorder: border(p.accent, 2),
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
          fontWeight: on ? AppType.heavy : AppType.strong,
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.surface,
      indicatorColor: Colors.transparent,
      selectedLabelTextStyle: textTheme.labelMedium?.copyWith(color: p.link, fontWeight: AppType.heavy),
      unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(color: p.muted),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg))),
      // Keeps sheets a readable width on tablets instead of stretching across a wide screen.
      constraints: const BoxConstraints(maxWidth: 480),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.surface,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: p.ink, fontWeight: AppType.strong),
      actionTextColor: p.link,
      closeIconColor: p.muted,
      shape: RoundedRectangleBorder(borderRadius: Radii.rMd, side: BorderSide(color: p.border)),
      elevation: 6,
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: p.primary),
    // Tabs use the button size (14); only the weight tells selected from unselected.
    tabBarTheme: TabBarThemeData(
      labelStyle: textTheme.labelLarge,
      unselectedLabelStyle: textTheme.labelLarge?.copyWith(fontWeight: AppType.strong),
    ),
    popupMenuTheme: PopupMenuThemeData(
      iconSize: AppIconSize.lg,
      iconColor: p.ink,
      textStyle: textTheme.bodyLarge,
      labelTextStyle: WidgetStatePropertyAll(textTheme.bodyLarge),
    ),
    tooltipTheme: TooltipThemeData(textStyle: textTheme.bodySmall?.copyWith(color: p.bg)),
    dialogTheme: DialogThemeData(
      titleTextStyle: textTheme.headlineSmall,
      contentTextStyle: textTheme.bodyMedium,
    ),
    dropdownMenuTheme: DropdownMenuThemeData(textStyle: textTheme.bodyLarge),
    menuButtonTheme: MenuButtonThemeData(style: ButtonStyle(textStyle: WidgetStatePropertyAll(textTheme.bodyLarge))),
    datePickerTheme: DatePickerThemeData(
      headerHeadlineStyle: textTheme.headlineSmall,
      headerHelpStyle: textTheme.labelMedium,
      weekdayStyle: textTheme.labelMedium,
      dayStyle: textTheme.bodyMedium,
      yearStyle: textTheme.bodyMedium,
    ),
    // Spinners are drawn by AppSpinner (size and stroke from one place); this only sets the colour.
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      side: BorderSide(color: p.muted, width: 1.5),
      visualDensity: VisualDensity.standard,
    ),
    radioTheme: const RadioThemeData(visualDensity: VisualDensity.standard),
    chipTheme: ChipThemeData(
      labelStyle: textTheme.labelMedium,
      secondaryLabelStyle: textTheme.labelMedium,
      iconTheme: IconThemeData(size: AppIconSize.sm, color: p.ink),
    ),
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
