import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'icons.dart';

/// Centres content and caps its width so forms stay readable on tablets.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = 480, this.padding});

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding ?? const EdgeInsets.symmetric(horizontal: Space.xl),
          child: child,
        ),
      ),
    );
  }
}

/// The UNI-SHOP logo mark on a transparent background (no app name text).
/// Picks the light or dark artwork so the navy part never disappears on dark screens.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.height = 40});

  /// Rendered height. The artwork keeps its own aspect ratio.
  final double height;

  static const _aspect = 720 / 431;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'UNI-SHOP',
      image: true,
      excludeSemantics: true,
      child: Image.asset(
        dark ? 'assets/images/logo_mark_dark.png' : 'assets/images/logo_mark.png',
        height: height,
        width: height * _aspect,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        gaplessPlayback: true,
        // Never leave a blank hole: say why in the console, and keep the space so the layout does not jump.
        errorBuilder: (_, error, __) {
          debugPrint('BrandMark: could not load the logo image: $error');
          return SizedBox(height: height, width: height * _aspect);
        },
      ),
    );
  }
}

/// Logo mark with the app name beside it ("Uni-" in the ink colour, "Shop" in the brand orange).
/// Used in the top bar and on the splash screen, so the logo never appears without its name.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, this.markHeight = 34, this.fontSize = AppType.brand, this.stacked = false});

  final double markHeight;
  final double fontSize;

  /// Name under the mark instead of beside it (splash screen).
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = (context.text.headlineSmall ?? const TextStyle()).copyWith(fontSize: fontSize, fontWeight: AppType.heavy, height: 1.1, letterSpacing: -0.4);
    final name = Text.rich(
      TextSpan(children: [
        TextSpan(text: 'Uni-', style: base.copyWith(color: p.ink)),
        TextSpan(text: 'Shop', style: base.copyWith(color: Brand.orange)),
      ]),
      maxLines: 1,
      softWrap: false,
    );
    return Semantics(
      label: 'UNI-SHOP',
      header: true,
      excludeSemantics: true,
      child: stacked
          ? Column(mainAxisSize: MainAxisSize.min, children: [BrandMark(height: markHeight), SizedBox(height: markHeight * 0.18), name])
          : Row(mainAxisSize: MainAxisSize.min, children: [BrandMark(height: markHeight), SizedBox(width: Space.sm), name]),
    );
  }
}

/// Plain icon shown at the top of auth and onboarding screens: no background and no border.
/// It changes with the screen (lock for sign in, mail for email steps, cap for university and so on);
/// the logo is not used here.
class AuthIcon extends StatelessWidget {
  const AuthIcon(this.icon, {super.key, this.size = 56});

  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) => Center(child: AppIcon(icon, size: size, color: context.palette.primary, strokeWidth: 1.8));
}

/// Centres a form vertically with equal space above and below. When the content is taller than the
/// screen (small phones, keyboard open) it scrolls instead.
class CenteredScroll extends StatelessWidget {
  const CenteredScroll({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(vertical: Space.xl),
          child: child,
        ),
      );
}

/// Screen title and supporting line used at the top of auth and wizard screens.
/// Auth screens pass [centered] so the title and paragraph sit in the middle.
class ScreenHeading extends StatelessWidget {
  const ScreenHeading(this.title, {super.key, this.subtitle, this.centered = false});

  final String title;
  final String? subtitle;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final align = centered ? TextAlign.center : TextAlign.start;
    final column = Column(
      crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, textAlign: align, style: context.text.displaySmall)),
        if (subtitle != null) ...[
          const SizedBox(height: Space.sm),
          Text(subtitle!, textAlign: align, style: context.text.bodyLarge?.copyWith(color: context.palette.muted)),
        ],
      ],
    );
    return centered ? SizedBox(width: double.infinity, child: column) : column;
  }
}
