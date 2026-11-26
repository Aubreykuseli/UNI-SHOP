import 'package:flutter/material.dart';

import '../theme/tokens.dart';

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
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Semantics(
      label: 'UNI-SHOP',
      image: true,
      excludeSemantics: true,
      child: Image.asset(
        dark ? 'assets/images/logo_mark_dark.png' : 'assets/images/logo_mark.png',
        height: height,
        width: height * _aspect,
        cacheHeight: (height * dpr).round(),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        gaplessPlayback: true,
      ),
    );
  }
}

/// Large centred logo shown at the top of every auth screen. No background, no app name.
class AuthLogo extends StatelessWidget {
  const AuthLogo({super.key, this.height = 112});

  final double height;

  @override
  Widget build(BuildContext context) => Center(child: BrandMark(height: height));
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
