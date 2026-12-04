import 'package:flutter/material.dart';
import '../../core/ui/web_back.dart';

import '../../core/di/service_locator.dart';
import '../../core/realtime/topic_bus.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/utils/errors.dart';
import '../../core/services/notification_service.dart';
import 'notifications_repository.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/ui/app_spinner.dart';

class NotificationPrefsScreen extends StatefulWidget {
  const NotificationPrefsScreen({super.key});

  @override
  State<NotificationPrefsScreen> createState() => _NotificationPrefsScreenState();
}

class _NotificationPrefsScreenState extends State<NotificationPrefsScreen> {
  final _repo = locator<NotificationsRepository>();
  NotificationPrefs? _prefs;
  bool _failed = false;
  LiveSubscription _live = LiveSubscription.none();

  /// Saves run one after another, so quick taps can never overwrite each other.
  Future<void> _saveChain = Future<void>.value();
  int _pending = 0;

  @override
  void initState() {
    super.initState();
    _load();
    // Changed on another device (or anywhere else): the switches follow at once.
    _live = liveRefresh({Topic.alertPrefs}, () => _load(quiet: true), every: const Duration(seconds: 1));
  }

  @override
  void dispose() {
    _live.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _failed = false);
    try {
      final p = await _repo.prefs();
      // While my own taps are still being saved, the screen already shows the newest choice.
      if (mounted && _pending == 0) setState(() => _prefs = p);
    } catch (_) {
      if (mounted && !quiet) setState(() => _failed = true);
    }
  }

  void _set(NotificationPrefs Function(NotificationPrefs) change) {
    final current = _prefs;
    if (current == null) return;
    final next = change(current);
    final turnedPushOn = next.push && !current.push;
    setState(() => _prefs = next);
    Haptic.toggle();
    _pending++;
    _saveChain = _saveChain.then((_) async {
      try {
        await _repo.savePrefs(next);
        // Turning push back on makes sure this phone is registered to receive it.
        if (turnedPushOn && locator.isRegistered<NotificationService>()) {
          await locator<NotificationService>().registerForCurrentUser();
        }
      } catch (e) {
        if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
      } finally {
        _pending--;
        // Show what the server really holds (after a failure this undoes the switch).
        if (mounted && _pending == 0) await _load(quiet: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final prefs = _prefs;
    return AppScaffold(
      appBar: AppBar(
        title: Text('Alert settings', style: context.text.titleLarge),
        automaticallyImplyLeading: false,
        leading: appBarBack(context),
      ),
      body: SafeArea(
        child: ContentWidth(
          maxWidth: 560,
          child: _failed
              ? Center(child: TextButton(onPressed: _load, child: const Text('We could not load your alert settings. Try again.')))
              : prefs == null
                  ? const Center(child: AppSpinner())
                  : ListView(
                      children: [
                        const SizedBox(height: Space.lg),
                        _Row('Push alerts', 'Alerts on this phone. Alerts inside the app still arrive.', prefs.push, (v) => _set((x) => x.copyWith(push: v))),
                        const Divider(),
                        _Row('Messages', 'New messages from buyers and sellers.', prefs.messages, (v) => _set((x) => x.copyWith(messages: v))),
                        const Divider(),
                        _Row('Billing and reminders', 'Payments, plan changes and renewal reminders.', prefs.billing, (v) => _set((x) => x.copyWith(billing: v))),
                        const Divider(),
                        _Row('Verification', 'Decisions on your ID verification.', prefs.verification, (v) => _set((x) => x.copyWith(verification: v))),
                        const Divider(),
                        _Row(
                          'Email reminders',
                          prefs.billing ? 'Plan and payment reminders by email as well.' : 'Turn on Billing and reminders to get these by email.',
                          prefs.billing && prefs.emailBilling,
                          prefs.billing ? (v) => _set((x) => x.copyWith(emailBilling: v)) : null,
                        ),
                        const SizedBox(height: Space.lg),
                        Text('Account and safety alerts, such as warnings, appeals and purchase confirmations, always arrive.', style: context.text.bodySmall?.copyWith(color: p.muted)),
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
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title, style: context.text.titleMedium),
        subtitle: Text(subtitle, style: context.text.bodySmall),
        value: value,
        onChanged: onChanged,
      );
}
