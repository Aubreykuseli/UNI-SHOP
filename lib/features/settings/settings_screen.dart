import 'package:flutter/material.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/powered_by.dart';
import '../account/account_standing_screen.dart';
import '../listings/favorites_screen.dart';
import '../notifications/notification_prefs_screen.dart';
import '../profile/presentation/edit_profile_screen.dart';
import 'about_sheet.dart';
import 'legal_screen.dart';

/// App settings: appearance, notifications, account and privacy, legal pages and about.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _push(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = locator<ThemeController>();
    return Scaffold(
      appBar: AppBar(
        title: Text('Settings', style: context.text.titleLarge),
        centerTitle: false,
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ContentWidth(
            maxWidth: 560,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const _Heading('Appearance'),
              ListenableBuilder(
                listenable: theme,
                builder: (context, _) => Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
                  for (final o in const <(ThemeMode, String)>[(ThemeMode.system, 'System default'), (ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark')])
                    ChoiceChip(
                      label: Text(o.$2),
                      selected: theme.mode == o.$1,
                      showCheckmark: false,
                      onSelected: (_) {
                        Haptic.toggle();
                        theme.setMode(o.$1);
                      },
                      selectedColor: p.primary,
                      labelStyle: context.text.labelMedium?.copyWith(color: theme.mode == o.$1 ? p.onPrimary : p.ink),
                      side: BorderSide(color: theme.mode == o.$1 ? p.primary : p.border),
                      shape: RoundedRectangleBorder(borderRadius: Radii.rSm),
                    ),
                ]),
              ),
              const _Heading('Alerts'),
              _Tile(icon: AppIcons.bell, label: 'Alert settings', onTap: () => _push(context, const NotificationPrefsScreen())),
              const _Heading('Account'),
              _Tile(icon: AppIcons.user, label: 'Edit profile and privacy', onTap: () => _push(context, const EditProfileScreen())),
              const Divider(),
              _Tile(icon: AppIcons.shieldCheck, label: 'Account standing', onTap: () => _push(context, const AccountStandingScreen())),
              const Divider(),
              _Tile(icon: AppIcons.bookmark, label: 'Saved items', onTap: () => _push(context, const FavoritesScreen())),
              const _Heading('About'),
              _Tile(icon: AppIcons.info, label: 'About UNI-SHOP', onTap: () => showAboutSheet(context)),
              const Divider(),
              _Tile(icon: AppIcons.receipt, label: 'Terms of Service', onTap: () => _push(context, const LegalDocScreen(title: 'Terms of Service', sections: termsSections))),
              const Divider(),
              _Tile(icon: AppIcons.shieldCheck, label: 'Privacy Policy', onTap: () => _push(context, const LegalDocScreen(title: 'Privacy Policy', sections: privacySections))),
              const SizedBox(height: Space.xl),
              Center(child: Text('Version $appVersion', style: context.text.bodySmall)),
              const Center(child: PoweredBy()),
              const SizedBox(height: Space.xl),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Space.xl, bottom: Space.sm),
        child: Semantics(header: true, child: Text(text, style: context.text.titleLarge)),
      );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        minVerticalPadding: Space.md,
        leading: AppIcon(icon, color: context.palette.ink),
        title: Text(label, style: context.text.titleMedium),
        trailing: AppIcon(AppIcons.chevronRight, color: context.palette.muted),
        onTap: () {
          Haptic.tap();
          onTap();
        },
      );
}
