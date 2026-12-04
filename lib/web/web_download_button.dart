import 'package:flutter/material.dart';

import '../core/navigation/app_navigator.dart';
import '../core/theme/tokens.dart';
import '../core/ui/icons.dart';
import 'web_download_page.dart';

/// "Download for Android" button for the website. It opens the download page, which explains how to
/// get the file and allow the install, and has the APK download button.
class AndroidDownloadButton extends StatelessWidget {
  const AndroidDownloadButton({super.key, this.compact = false, this.mini = false, this.onOpen});

  /// Small version for the phone top bar: a 36 high badge, or just the Android mark on very narrow screens.
  final bool mini;

  /// Called before the page opens (the footer uses it to scroll back to the top).
  final VoidCallback? onOpen;

  /// Smaller version for tight places such as the footer.
  final bool compact;

  void _open(BuildContext context) {
    onOpen?.call();
    final nav = AppNavigator.activeNav ?? Navigator.of(context);
    nav.push(MaterialPageRoute<void>(builder: (_) => const WebDownloadPage()));
  }

  @override
  Widget build(BuildContext context) => AndroidBadgeButton(
        compact: compact,
        mini: mini,
        semanticLabel: 'How to download and install the UNI-SHOP Android app',
        onTap: () => _open(context),
      );
}

/// The black Android badge. One widget, used by the sidebar, footer, home and the download page, so the
/// download button looks the same everywhere.
class AndroidBadgeButton extends StatelessWidget {
  const AndroidBadgeButton({
    super.key,
    required this.onTap,
    this.topLine = 'Download for',
    this.bottomLine = 'Android (APK)',
    this.semanticLabel = 'Download the UNI-SHOP Android app',
    this.compact = false,
    this.mini = false,
  });

  /// 36 high for the phone top bar. Shows the words when there is room and only the Android mark below 400 wide.
  final bool mini;

  final VoidCallback onTap;
  final String topLine;
  final String bottomLine;
  final String semanticLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    const bg = Color(0xFF000000);
    const fg = Color(0xFFFFFFFF);
    if (mini) {
      final iconOnly = MediaQuery.sizeOf(context).width < 400;
      return Semantics(
        button: true,
        link: true,
        label: semanticLabel,
        excludeSemantics: true,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(borderRadius: Radii.rMd, side: const BorderSide(color: Color(0xFFA6A6A6))),
          child: InkWell(
            borderRadius: Radii.rMd,
            onTap: onTap,
            child: SizedBox(
              height: 36,
              width: iconOnly ? 36 : null,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: iconOnly ? 0 : Space.sm + 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AppIcon(AppIcons.android, size: AppIconSize.md, color: const Color(0xFF3DDC84), strokeWidth: 1.7),
                    if (!iconOnly) ...[
                      const SizedBox(width: Space.sm),
                      Text(topLine == 'Download for' ? 'Get the app' : 'Download', style: t.labelLarge?.copyWith(color: fg, fontWeight: FontWeight.w800)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final height = compact ? 46.0 : 54.0;
    return Semantics(
      button: true,
      link: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(borderRadius: Radii.rMd, side: const BorderSide(color: Color(0xFFA6A6A6))),
        child: InkWell(
          borderRadius: Radii.rMd,
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? Space.md : Space.lg),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(AppIcons.android, size: compact ? 26 : 30, color: const Color(0xFF3DDC84), strokeWidth: 1.7),
                  const SizedBox(width: Space.md),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(topLine, style: t.labelMedium?.copyWith(color: fg, height: 1.1)),
                      Text(bottomLine, style: (compact ? t.titleSmall : t.titleMedium)?.copyWith(color: fg, fontWeight: FontWeight.w800, height: 1.15)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
