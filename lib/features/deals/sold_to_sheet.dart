import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/verified_badge.dart';
import '../../core/utils/errors.dart';
import '../auth/presentation/registration/user_avatar.dart';
import '../home/data/listings_repository.dart';
import 'deals_repository.dart';
import '../../core/ui/sheets.dart';

/// "Who bought it?": the seller picks a chat partner, who is then asked to confirm.
/// Returns true when the listing was marked sold.
Future<bool> showSoldToSheet(BuildContext context, Listing listing) async {
  final done = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _SoldToSheet(listing: listing),
  );
  return done == true;
}

class _SoldToSheet extends StatefulWidget {
  const _SoldToSheet({required this.listing});
  final Listing listing;

  @override
  State<_SoldToSheet> createState() => _SoldToSheetState();
}

class _SoldToSheetState extends State<_SoldToSheet> {
  final _deals = DealsRepository(locator<SupabaseClient>());
  late Future<List<ChatPartner>> _partners = _deals.chatPartners(widget.listing.id);
  bool _busy = false;
  String? _error;

  Future<void> _pick(ChatPartner c) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _deals.markSoldTo(widget.listing.id, c.buyerId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      showAppSnack(context, 'Marked as sold. ${c.name} will be asked to confirm.');
    } catch (e, st) {
      reportError(e, st, where: 'mark_sold_to');
      if (mounted) setState(() => _error = friendlyMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _soldElsewhere() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await locator<ListingsRepository>().setStatus(widget.listing.id, 'sold');
      if (mounted) Navigator.of(context).pop(true);
    } catch (e, st) {
      reportError(e, st, where: 'mark_sold_elsewhere');
      if (mounted) setState(() => _error = friendlyMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Who bought it?', style: context.text.headlineSmall),
            const SizedBox(height: Space.sm),
            Text(
              'Pick the person you sold "${widget.listing.title}" to. They will be asked to confirm, and then they can review you.',
              style: context.text.bodyLarge?.copyWith(color: p.muted),
            ),
            const SizedBox(height: Space.lg),
            FutureBuilder<List<ChatPartner>>(
              future: _partners,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(padding: EdgeInsets.all(Space.lg), child: Center(child: CircularProgressIndicator(strokeWidth: 2.6)));
                }
                if (snap.hasError) {
                  return Row(children: [
                    Expanded(child: Text('We could not load the people who chatted with you. Try again.', style: context.text.bodyMedium)),
                    TextButton(onPressed: () => setState(() => _partners = _deals.chatPartners(widget.listing.id)), child: const Text('Try again')),
                  ]);
                }
                final list = snap.data ?? const <ChatPartner>[];
                if (list.isEmpty) {
                  return Text('Nobody has chatted about this listing yet. If you sold it somewhere else, choose that option below.', style: context.text.bodyMedium);
                }
                return Column(children: [
                  for (final c in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      enabled: c.replied && !_busy,
                      leading: UserAvatar(name: c.name, path: c.avatarPath, size: 44),
                      title: Row(children: [
                        Flexible(child: Text(c.name, overflow: TextOverflow.ellipsis, style: context.text.titleMedium)),
                        const SizedBox(width: Space.sm),
                        VerifiedBadge(verified: c.verified, compact: true),
                      ]),
                      subtitle: Text(c.replied ? 'Chatted with you' : 'You both need to message each other first', style: context.text.bodySmall),
                      onTap: () {
                        Haptic.tap();
                        _pick(c);
                      },
                    ),
                ]);
              },
            ),
            if (_error != null) ...[const SizedBox(height: Space.md), InlineNotice(_error!)],
            const SizedBox(height: Space.lg),
            AppButton(label: 'Sold somewhere else', variant: AppButtonVariant.outlined, loading: _busy, onPressed: _soldElsewhere),
            const SizedBox(height: Space.sm),
            Text('Sales outside UNI-SHOP cannot be reviewed.', style: context.text.bodySmall?.copyWith(color: p.muted)),
          ]),
        ),
      ),
    );
  }
}
