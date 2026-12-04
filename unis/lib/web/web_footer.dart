import 'package:flutter/material.dart';

import '../core/navigation/app_navigator.dart';
import '../core/theme/tokens.dart';
import '../core/ui/layout.dart';
import '../core/ui/powered_by.dart';
import 'web_layout.dart';
import '../features/settings/legal_screen.dart';
import 'web_download_button.dart';
import 'web_pages.dart';

/// The site footer. It sits at the end of the page in the middle column (the sidebars stay in place) and is
/// reached by scrolling past the end of the page.
class WebFooter extends StatelessWidget {
  const WebFooter({super.key, this.onNavigate});

  /// Called when a footer link is used, so the shell can scroll back to the top.
  final VoidCallback? onNavigate;

  void _open(BuildContext context, Widget page) {
    onNavigate?.call();
    final nav = AppNavigator.activeNav ?? Navigator.of(context);
    nav.push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _tab(int tab) {
    onNavigate?.call();
    AppNavigator.goToTab(tab);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final year = DateTime.now().year;

    Widget column(String title, List<(String, VoidCallback)> links) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.titleMedium),
          const SizedBox(height: Space.sm),
          for (final l in links)
            InkWell(
              borderRadius: Radii.rSm,
              onTap: l.$2,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.xs + 2, horizontal: 2),
                child: Text(l.$1, style: t.bodyMedium?.copyWith(color: p.muted)),
              ),
            ),
        ],
      );
    }

    final brand = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BrandLockup(markHeight: 30, fontSize: AppType.brand),
        const SizedBox(height: Space.md),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Padding(
            padding: const EdgeInsets.only(right: Space.lg),
            child: Text(
            'The marketplace for students in Malawi. Buy and sell products and services with people on your campus.',
            style: t.bodyMedium?.copyWith(color: p.muted),
            softWrap: true,
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        AndroidDownloadButton(compact: true, onOpen: onNavigate),
      ],
    );

    final marketplace = column('Marketplace', [
      ('Home', () => _tab(AppNavigator.tabHome)),
      ('Browse listings', () => _tab(AppNavigator.tabBrowse)),
      ('Sellers', () => _tab(AppNavigator.tabSellers)),
    ]);
    final support = column('Support', [
      ('About us', () => _open(context, const WebInfoPage.about())),
      ('Help and FAQ', () => _open(context, const WebInfoPage.help())),
      ('Safety guidelines', () => _open(context, const WebInfoPage.safety())),
      ('Contact us', () => _open(context, const WebInfoPage.contact())),
    ]);
    final legal = column('Legal', [
      ('Terms of Service', () => _open(context, const LegalDocScreen(title: 'Terms of Service', sections: termsSections))),
      ('Privacy Policy', () => _open(context, const LegalDocScreen(title: 'Privacy Policy', sections: privacySections))),
    ]);

    return Container(
      width: double.infinity,
      // No fill and no top line: the footer sits on the page background.
      color: Colors.transparent,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: WebBreakpoints.maxShellWidth),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, Space.xxl, Space.xl, Space.lg),
            child: LayoutBuilder(builder: (context, box) {
          // Four columns need room for the description and the download button; below this they wrap instead.
          final wide = box.maxWidth >= 860;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 4, child: brand),
                    const SizedBox(width: Space.xxl),
                    Expanded(flex: 2, child: marketplace),
                    const SizedBox(width: Space.xl),
                    Expanded(flex: 2, child: support),
                    const SizedBox(width: Space.xl),
                    Expanded(flex: 2, child: legal),
                  ],
                )
              else
                Wrap(
                  spacing: Space.xxl,
                  runSpacing: Space.xl,
                  children: [
                    SizedBox(width: box.maxWidth, child: brand),
                    marketplace,
                    support,
                    legal,
                  ],
                ),
              const SizedBox(height: Space.xl),
              Divider(color: p.border, height: 1),
              const SizedBox(height: Space.sm),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.lg,
                runSpacing: Space.xs,
                children: [
                  Text('Copyright $year UNI-SHOP. All rights reserved.', style: t.bodySmall?.copyWith(color: p.muted)),
                  const PoweredBy(),
                ],
              ),
              ),
            ],
          );
            }),
          ),
        ),
      ),
    );
  }
}
