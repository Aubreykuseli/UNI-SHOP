import 'package:flutter/material.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/powered_by.dart';
import '../../core/utils/errors.dart';
import 'notifications_repository.dart';
import '../../core/ui/app_scaffold.dart';

class NotificationPrefsScreen extends StatefulWidget {
  const NotificationPrefsScreen({super.key});

  @override
  State<NotificationPrefsScreen> createState() => _NotificationPrefsScreenState();
}

class _NotificationPrefsScreenState extends State<NotificationPrefsScreen> {
  final _repo = locator<NotificationsRepository>();
  NotificationPrefs? _prefs;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final p = await _repo.prefs();
      if (mounted) setState(() => _prefs = p);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _set(NotificationPrefs next) async {
    final old = _prefs;
    setState(() => _prefs = next);
    Haptic.toggle();
    try {
      await _repo.savePrefs(next);
    } catch (e) {
      if (mounted) {
        setState(() => _prefs = old);
        showAppSnack(context, friendlyMessage(e), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final prefs = _prefs;
    return AppScaffold(
      appBar: AppBar(
        title: Text('Alert settings', style: context.text.titleLarge),
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: SafeArea(
        child: ContentWidth(
          maxWidth: 560,
          child: _failed
              ? Center(child: TextButton(onPressed: _load, child: const Text('Could not load. Try again')))
              : prefs == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      children: [
                        const SizedBox(height: Space.lg),
                        _Row('Push alerts', 'Alerts on this phone. Alerts inside the app still arrive.', prefs.push, (v) => _set(prefs.copyWith(push: v))),
                        const Divider(),
                        _Row('Messages', 'New messages from buyers and sellers.', prefs.messages, (v) => _set(prefs.copyWith(messages: v))),
                        const Divider(),
                        _Row('Billing and reminders', 'Payments, plan changes and renewal reminders.', prefs.billing, (v) => _set(prefs.copyWith(billing: v))),
                        const Divider(),
                        _Row('Verification', 'Decisions on your ID verification.', prefs.verification, (v) => _set(prefs.copyWith(verification: v))),
                        const Divider(),
                        _Row('Email reminders', 'Plan and payment reminders by email as well.', prefs.emailBilling, (v) => _set(prefs.copyWith(emailBilling: v))),
                        const SizedBox(height: Space.xl),
                        const Center(child: PoweredBy()),
                        const Center(child: PoweredBySocial()),
                        const SizedBox(height: Space.xl),
                      ],
                    ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.title, this.subtitle, this.value, this.onChanged);
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title, style: context.text.titleMedium),
        subtitle: Text(subtitle, style: context.text.bodySmall),
        value: value,
        onChanged: onChanged,
      );
}
