import 'package:flutter/material.dart';
import '../core/ui/web_back.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import '../core/theme/tokens.dart';
import '../core/ui/app_scaffold.dart';
import '../core/ui/icons.dart';
import '../core/ui/layout.dart';
import 'web_download_button.dart';

class _Step {
  const _Step(this.title, this.body, [this.tips = const []]);
  final String title;
  final String body;
  final List<String> tips;
}

/// How to download and install the Android app from the website. The APK is not from the Play Store, so
/// Android asks the person to allow installs from their browser; this page walks them through it.
class WebDownloadPage extends StatelessWidget {
  const WebDownloadPage({super.key});

  static const String path = '/download';

  static const _steps = <_Step>[
    _Step(
      'Download the app file',
      'Tap the Download button above on your Android phone. The file is called uni-shop.apk and saves to your Downloads folder.',
      [
        'Chrome may say "This type of file can harm your device". This appears for every app outside the Play Store. Tap Download anyway or Keep.',
        'Use Wi-Fi or enough data. Wait until the download finishes.',
      ],
    ),
    _Step(
      'Open the downloaded file',
      'Tap Open on the download notification, or open the Files (or My Files) app, go to Downloads and tap uni-shop.apk.',
    ),
    _Step(
      'Allow installs from your browser',
      'Android blocks apps from outside the Play Store until you allow it. When it says "For your security, your phone is not allowed to install unknown apps from this source", tap Settings.',
      [
        'Turn on Allow from this source, then press back to return to the installer.',
        'Android 7 and older: open Settings, then Security, then turn on Unknown sources and confirm.',
        'On some phones the switch is under Settings, Apps, Special access, Install unknown apps. Choose the browser you used (Chrome, Firefox, Samsung Internet) and allow it.',
      ],
    ),
    _Step(
      'Install',
      'Tap Install and wait a few seconds.',
      [
        'If Google Play Protect says the app was not scanned or is blocked, tap More details, then Install anyway.',
        'If you are asked to scan the app, you can tap Scan app or Install without scanning.',
      ],
    ),
    _Step(
      'Open UNI-SHOP',
      'Tap Open, or find UNI-SHOP on your home screen. Sign in with the same account you use on the website.',
      [
        'For safety, you can go back to the same settings screen and turn off Allow from this source for your browser.',
      ],
    ),
  ];

  static const _help = <(String, String)>[
    ('App not installed', 'Remove an older copy of UNI-SHOP first, check you have free storage, then download the file again.'),
    ('The file will not open', 'The download may be incomplete. Delete uni-shop.apk from Downloads and download it again on a steady connection.'),
    ('I cannot find the switch', 'Open Settings and search for "install unknown apps", then choose your browser from the list.'),
    ('Updating the app', 'Download the newest file the same way and install it over the old one. Your account and data stay.'),
    ('iPhone', 'This file works on Android phones only. On an iPhone, use UNI-SHOP in your browser.'),
  ];

  Future<void> _download() => launchUrl(Uri.parse(AppConfig.androidApkUrl), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    return AppScaffold(
      appBar: AppBar(
        title: Text('Download the Android app', style: t.titleLarge),
        centerTitle: false,
        automaticallyImplyLeading: false,
        leading: appBarBack(context, onPressed: () => Navigator.of(context).maybePop()),
      ),
      body: SingleChildScrollView(
        child: ContentWidth(
          maxWidth: 760,
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: Space.xl),
              // The title is in the app bar above: the page does not repeat it, it starts with the intro.
              Text(
                'The app is installed from a file instead of the Play Store, so Android asks you to allow it once. Follow the steps below. It takes about two minutes.',
                style: t.bodyLarge?.copyWith(color: p.muted),
              ),
              const SizedBox(height: Space.lg),
              Align(
                alignment: Alignment.centerLeft,
                child: AndroidBadgeButton(
                  topLine: 'Download',
                  bottomLine: 'Android (APK)',
                  semanticLabel: 'Download the UNI-SHOP Android app file',
                  onTap: _download,
                ),
              ),
              const SizedBox(height: Space.xl),
              for (var i = 0; i < _steps.length; i++) _StepCard(number: i + 1, step: _steps[i]),
              const SizedBox(height: Space.md),
              Text('If something goes wrong', style: t.titleLarge),
              const SizedBox(height: Space.md),
              for (final h in _help)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: Space.md),
                  padding: const EdgeInsets.all(Space.lg),
                  decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(h.$1, style: t.titleMedium),
                      const SizedBox(height: Space.xs),
                      Text(h.$2, style: t.bodyLarge),
                    ],
                  ),
                ),
              const SizedBox(height: Space.sm),
              Text(
                'Only download UNI-SHOP from this website. The file does not ask for anything unusual, and staff will never ask for your password or codes.',
                style: t.bodySmall?.copyWith(color: p.muted),
              ),
              const SizedBox(height: Space.xl),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({required this.number, required this.step});
  final int number;
  final _Step step;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: Space.md),
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border), color: p.surface),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: p.accent),
            child: Text('$number', style: t.titleMedium?.copyWith(color: p.onAccent, fontWeight: FontWeight.w800, height: 1)),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(step.title, style: t.titleMedium),
                const SizedBox(height: Space.xs),
                SelectableText(step.body, style: t.bodyLarge),
                for (final tip in step.tips) ...[
                  const SizedBox(height: Space.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(padding: const EdgeInsets.only(top: 3, right: Space.sm), child: AppIcon(AppIcons.info, size: 16, color: p.muted)),
                      Expanded(child: Text(tip, style: t.bodyMedium?.copyWith(color: p.muted))),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
