import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import 'icons.dart';
import '../theme/tokens.dart';

/// "Powered By MTech Systems". Opens a mailto link to the support address.
class PoweredBy extends StatelessWidget {
  const PoweredBy({super.key, this.mutedColor, this.nameColor});

  final Color? mutedColor;
  final Color? nameColor;

  Future<void> _open() async {
    final uri = Uri.parse('mailto:${AppConfig.supportEmail}?subject=${Uri.encodeComponent('UNI-SHOP')}');
    try {
      await launchUrl(uri);
    } catch (_) {
      // No mail app available. Nothing to show.
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final muted = mutedColor ?? p.muted;
    final name = nameColor ?? p.ink;
    final base = context.text.bodyMedium!;
    return Semantics(
      button: true,
      label: 'Powered by MTech Systems. Opens an email to the developer.',
      excludeSemantics: true,
      child: InkWell(
        onTap: _open,
        borderRadius: Radii.rSm,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
            child: Center(
              widthFactor: 1,
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'Powered By ', style: base.copyWith(color: muted)),
                  TextSpan(text: 'MTech Systems', style: base.copyWith(color: name, fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Facebook and email icon buttons for the developer, shown under [PoweredBy].
class PoweredBySocial extends StatelessWidget {
  const PoweredBySocial({super.key});

  Future<void> _launch(Uri uri, {LaunchMode mode = LaunchMode.platformDefault}) async {
    try {
      await launchUrl(uri, mode: mode);
    } catch (_) {
      // No app available to handle the link. Nothing to show.
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Facebook',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: () => _launch(Uri.parse(AppConfig.developerFacebookUrl), mode: LaunchMode.externalApplication),
          icon: const AppIcon(AppIcons.facebookBrand, size: 26, brand: true, semanticLabel: 'MTech Systems on Facebook'),
        ),
        const SizedBox(width: Space.sm),
        IconButton(
          tooltip: 'Email',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: () => _launch(Uri.parse('mailto:${AppConfig.supportEmail}?subject=${Uri.encodeComponent('UNI-SHOP')}')),
          icon: AppIcon(AppIcons.mail, size: 26, color: p.ink, semanticLabel: 'Email MTech Systems'),
        ),
      ],
    );
  }
}
