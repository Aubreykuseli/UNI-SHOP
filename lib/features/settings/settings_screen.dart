import 'package:flutter/material.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/presence_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/utils/errors.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/powered_by.dart';
import '../account/account_standing_screen.dart';
import '../auth/presentation/auth_helpers.dart';
import '../notifications/notification_prefs_screen.dart';
import 'about_sheet.dart';
import 'legal_screen.dart';
import '../../core/ui/app_scaffold.dart';

/// App settings: appearance, notifications, account and privacy, legal pages and about.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _push(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = locator<ThemeController>();
    return AppScaffold(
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
              _Tile(icon: AppIcons.settings, label: 'Alert settings', onTap: () => _push(context, const NotificationPrefsScreen())),
              const _Heading('Privacy'),
              const _PresenceTile(),
              const _Heading('Account'),
              _Tile(icon: AppIcons.shield, label: 'Account standing', onTap: () => _push(context, const AccountStandingScreen())),
              const _Heading('About'),
              _Tile(icon: AppIcons.info, label: 'About UNI-SHOP', onTap: () => showAboutSheet(context)),
              const Divider(),
              _Tile(icon: AppIcons.fileText, label: 'Terms of Service', onTap: () => _push(context, const LegalDocScreen(title: 'Terms of Service', sections: termsSections))),
              const Divider(),
              _Tile(icon: AppIcons.lock, label: 'Privacy Policy', onTap: () => _push(context, const LegalDocScreen(title: 'Privacy Policy', sections: privacySections))),
              const SizedBox(height: Space.xl),
              Center(child: Text('Version $appVersion', style: context.text.bodySmall)),
              const Center(child: PoweredBy()),
              const Center(child: PoweredBySocial()),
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

/// Show online status and last seen. Like WhatsApp, turning it off also hides other people's status from you.
class _PresenceTile extends StatefulWidget {
  const _PresenceTile();

  @override
  State<_PresenceTile> createState() => _PresenceTileState();
}

class _PresenceTileState extends State<_PresenceTile> {
  final _presence = locator<PresenceService>();
  bool _saving = false;
  VoidCallback? _release;

  @override
  void initState() {
    super.initState();
    _release = _presence.watchSharing();
    // The switch shows the live setting, so it follows changes made on another device.
    _presence.sharingNow.addListener(_onLive);
    session.addListener(_onLive);
  }

  @override
  void dispose() {
    _release?.call();
    _presence.sharingNow.removeListener(_onLive);
    session.removeListener(_onLive);
    super.dispose();
  }

  void _onLive() {
    if (mounted) setState(() {});
  }

  Future<void> _change(bool v) async {
    if (!session.signedIn) {
      await requireAuth(context, reason: 'Sign in to change your privacy settings.');
      return;
    }
    Haptic.toggle();
    setState(() => _saving = true);
    try {
      await _presence.setSharing(v);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      secondary: AppIcon(AppIcons.eye, color: p.ink),
      title: Text('Online status and last seen', style: context.text.titleMedium),
      subtitle: Text('People you chat with see when you are online. If you turn this off, you will not see theirs either.', style: context.text.bodySmall),
      value: _presence.sharingNow.value,
      onChanged: _saving ? null : _change,
    );
  }
}
