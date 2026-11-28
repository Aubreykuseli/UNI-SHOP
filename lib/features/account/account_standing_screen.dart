import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/app_text_field.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/skeleton.dart';
import '../../core/ui/state_message.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';

class _Strike {
  const _Strike({required this.id, required this.level, required this.reason, required this.issuedAt, required this.appealStatus});

  final String id;
  final String level;
  final String reason;
  final DateTime issuedAt;
  final String appealStatus; // none | submitted | upheld | overturned

  String get levelLabel => switch (level) {
        'warning' => 'Warning',
        'content_removed' => 'Content removed',
        'suspension' => 'Suspension',
        _ => 'Notice',
      };
}

/// Shows whether the account is in good standing, any warnings or suspensions, and lets the
/// person appeal a decision once.
class AccountStandingScreen extends StatefulWidget {
  const AccountStandingScreen({super.key});

  @override
  State<AccountStandingScreen> createState() => _AccountStandingScreenState();
}

class _AccountStandingScreenState extends State<AccountStandingScreen> {
  final _client = locator<SupabaseClient>();
  List<_Strike> _strikes = const [];
  DateTime? _suspendedUntil;
  bool _loading = true;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final rows = await _client.rpc('my_strikes') as List;
      final list = rows.map((r) => Map<String, dynamic>.from(r as Map)).toList();
      DateTime? until;
      if (list.isNotEmpty && list.first['suspended_until'] != null) {
        until = DateTime.parse(list.first['suspended_until'] as String).toLocal();
      }
      if (!mounted) return;
      setState(() {
        _strikes = [
          for (final m in list)
            _Strike(
              id: m['id'] as String,
              level: m['level'] as String,
              reason: m['reason'] as String,
              issuedAt: DateTime.parse(m['issued_at'] as String).toLocal(),
              appealStatus: m['appeal_status'] as String,
            ),
        ];
        _suspendedUntil = until;
        _loading = false;
      });
    } catch (e, st) {
      reportError(e, st, where: 'my_strikes');
      if (mounted) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  bool get _suspended => _suspendedUntil != null && _suspendedUntil!.isAfter(DateTime.now());

  Future<void> _appeal(_Strike s) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AppealForm(strike: s),
    );
    if (sent == true) {
      if (mounted) showAppSnack(context, 'Appeal sent. We will review it and let you know.');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: Text('Account standing', style: context.text.titleLarge),
        centerTitle: false,
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: _loading
              ? ListView(padding: const EdgeInsets.all(Space.lg), children: const [Skeleton(height: 96), SizedBox(height: Space.md), Skeleton(height: 120)])
              : _error
                  ? ScrollableCenter(child: StateMessage(icon: AppIcons.wifiOff, title: 'Could not load this', message: 'Check your connection and try again.', actionLabel: 'Try again', onAction: _load))
                  : ListView(children: [
                      ContentWidth(
                        maxWidth: 560,
                        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.xl),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _Summary(suspended: _suspended, until: _suspendedUntil, hasStrikes: _strikes.isNotEmpty),
                          if (_strikes.isNotEmpty) ...[
                            const SizedBox(height: Space.xl),
                            Semantics(header: true, child: Text('History', style: context.text.titleLarge)),
                            const SizedBox(height: Space.md),
                            for (final s in _strikes) _StrikeCard(strike: s, onAppeal: () => _appeal(s)),
                          ],
                        ]),
                      ),
                    ]),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.suspended, required this.until, required this.hasStrikes});

  final bool suspended;
  final DateTime? until;
  final bool hasStrikes;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final forever = until != null && until!.year > 3000;
    final (icon, color, title, message) = suspended
        ? (AppIcons.alert, p.error, 'Account suspended', forever ? 'Your account is suspended until further notice. Your listings are hidden and you cannot post or chat.' : 'Your account is suspended until ${shortDate(until!)}. Your listings are hidden and you cannot post or chat.')
        : hasStrikes
            ? (AppIcons.alert, p.link, 'Your account is active', 'You have notices on your account. See below.')
            : (AppIcons.shieldCheck, p.success, 'In good standing', 'No warnings or restrictions on your account.');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
      child: Row(children: [
        AppIcon(icon, size: 30, color: color),
        const SizedBox(width: Space.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.text.titleMedium),
            const SizedBox(height: 2),
            Text(message, style: context.text.bodyMedium),
          ]),
        ),
      ]),
    );
  }
}

class _StrikeCard extends StatelessWidget {
  const _StrikeCard({required this.strike, required this.onAppeal});

  final _Strike strike;
  final VoidCallback onAppeal;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final status = switch (strike.appealStatus) {
      'submitted' => 'Appeal under review',
      'upheld' => 'Appeal reviewed. The decision stands.',
      'overturned' => 'Appeal accepted. The decision was reversed.',
      _ => null,
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: Space.md),
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(strike.levelLabel, style: context.text.titleMedium)),
          Text(shortDate(strike.issuedAt), style: context.text.bodySmall),
        ]),
        const SizedBox(height: Space.xs),
        Text(strike.reason, style: context.text.bodyMedium),
        const SizedBox(height: Space.md),
        if (status != null)
          Text(status, style: context.text.labelMedium?.copyWith(color: strike.appealStatus == 'overturned' ? p.success : p.muted))
        else
          AppButton(label: 'Appeal this decision', compact: true, variant: AppButtonVariant.outlined, onPressed: onAppeal),
      ]),
    );
  }
}

class _AppealForm extends StatefulWidget {
  const _AppealForm({required this.strike});
  final _Strike strike;

  @override
  State<_AppealForm> createState() => _AppealFormState();
}

class _AppealFormState extends State<_AppealForm> {
  String _message = '';
  bool _flagged = false;
  bool _busy = false;
  String? _error;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await locator<SupabaseClient>().rpc('appeal_strike', params: {'p_strike': widget.strike.id, 'p_message': _message.trim()});
      if (mounted) Navigator.of(context).pop(true);
    } catch (e, st) {
      reportError(e, st, where: 'appeal_strike');
      if (mounted) setState(() => _error = friendlyMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Appeal this decision', style: context.text.headlineSmall),
          const SizedBox(height: Space.sm),
          Text('${widget.strike.levelLabel}: ${widget.strike.reason}', style: context.text.bodyMedium?.copyWith(color: p.muted)),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Why is this wrong?',
            minLines: 4,
            maxLines: 6,
            maxLength: 1000,
            moderated: true,
            onFlagChanged: (f) => setState(() => _flagged = f),
            onChanged: (v) => setState(() => _message = v),
          ),
          const SizedBox(height: Space.xs),
          Text('You can appeal each decision once.', style: context.text.bodySmall),
          if (_error != null) ...[const SizedBox(height: Space.md), InlineNotice(_error!)],
          const SizedBox(height: Space.lg),
          AppButton(label: 'Send appeal', loading: _busy, onPressed: (_message.trim().length < 10 || _flagged) ? null : _send),
        ]),
      ),
    );
  }
}
