import 'dart:async';

import '../../core/utils/formatters.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/ui/web_back.dart';
import '../dashboard/dashboard_screen.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/charts.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/skeleton.dart';
import '../../core/ui/state_message.dart';
import '../../core/utils/errors.dart';
import '../home/data/listings_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/realtime/topic_bus.dart';
import '../../core/ui/net_image.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/config/app_config.dart';
import '../../core/ui/buttons.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  final _client = locator<SupabaseClient>();
  int _days = 30;
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _error = false;
  Timer? _timer;
  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    _load();
    // Near real-time: refresh while the screen is open.
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
    _live = liveRefresh({Topic.listings, Topic.deals}, () => _load(silent: true));
  }

  @override
  void dispose() {
    _live.cancel();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    try {
      final res = await _client.rpc('seller_analytics', params: {'p_days': _days});
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(res as Map);
        _loading = false;
      });
    } catch (e, st) {
      reportError(e, st, where: 'analytics');
      if (mounted && !silent) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = _data;
    final totals = (d?['totals'] as Map?) ?? const {};
    int t(String k) => (totals[k] as num?)?.toInt() ?? 0;
    final series = ((d?['series'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final listings = ((d?['listings'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final labels = [for (final s in series) (s['day'] as String).substring(5)];
    final clicks = t('message_clicks') + t('whatsapp_clicks');

    return AppScaffold(
      appBar: AppBar(
        title: Text('Analytics', style: context.text.titleLarge),
        automaticallyImplyLeading: false,
        leading: appBarBackTo(context, label: 'Back to dashboard', onPressed: () => backToPage<DashboardScreen>(context, () => const DashboardScreen())),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            Haptic.tap();
            await _load(silent: true);
          },
          child: _loading
              ? const Padding(padding: EdgeInsets.all(Space.lg), child: Column(children: [Skeleton(height: 90), SizedBox(height: Space.md), Skeleton(height: 180), SizedBox(height: Space.md), Skeleton(height: 120)]))
              : _error
                  ? ScrollableCenter(child: StateMessage.loadFailed(what: 'analytics', onRetry: _load))
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        ContentWidth(
                          maxWidth: 640,
                          padding: const EdgeInsets.all(Space.lg),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Wrap(spacing: Space.sm, children: [
                              for (final r in const [7, 30, 90])
                                ChoiceChip(
                                  label: Text('Last $r days'),
                                  selected: _days == r,
                                  onSelected: (_) {
                                    Haptic.toggle();
                                    setState(() => _days = r);
                                    _load();
                                  },
                                  selectedColor: p.primary,
                                  labelStyle: context.text.labelMedium?.copyWith(color: _days == r ? p.onPrimary : p.ink),
                                  showCheckmark: false,
                                  side: BorderSide(color: _days == r ? p.primary : p.border),
                                  shape: RoundedRectangleBorder(borderRadius: Radii.rSm),
                                ),
                            ]),
                            const SizedBox(height: Space.lg),
                            LayoutBuilder(builder: (context, c) {
                              final w = (c.maxWidth - Space.md) / 2;
                              Widget tile(String label, int v, String icon) => SizedBox(width: w, child: _Stat(label: label, value: v, icon: icon));
                              return Wrap(spacing: Space.md, runSpacing: Space.md, children: [
                                tile('Views', t('views'), AppIcons.eyeStat),
                                tile('Unique viewers', t('unique_viewers'), AppIcons.user),
                                tile('Contact clicks', clicks, AppIcons.message),
                                tile('Saved', t('favorites'), AppIcons.heart),
                                tile('Shares', t('shares'), AppIcons.share),
                                tile('Chats started', t('conversations'), AppIcons.send),
                              ]);
                            }),
                            const SizedBox(height: Space.xl),
                            Text('Daily activity', style: context.text.titleLarge),
                            const SizedBox(height: Space.sm),
                            Row(children: [
                              _Legend(color: p.primary, label: 'Views'),
                              const SizedBox(width: Space.lg),
                              _Legend(color: Brand.orange, label: 'Contact clicks'),
                            ]),
                            const SizedBox(height: Space.md),
                            if (t('views') == 0 && clicks == 0)
                              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('No activity yet. Views and clicks show up here as students open your listings.', style: context.text.bodyMedium?.copyWith(color: p.muted)),
                                if (session.profile != null) ...[
                                  const SizedBox(height: Space.lg),
                                  AppButton(
                                    label: 'Share your shop',
                                    variant: AppButtonVariant.outlined,
                                    leading: AppIcon(AppIcons.share, size: 18, color: p.ink),
                                    onPressed: () => Share.share('${session.profile!.displayName} on UNI-SHOP: ${AppConfig.profileBaseUrl}/${session.profile!.id}'),
                                  ),
                                ],
                              ])
                            else
                              LineChart(
                                labels: labels,
                                series: [
                                  ChartSeries('Views', [for (final s in series) s['views'] as num], p.primary),
                                  ChartSeries('Contact clicks', [for (final s in series) s['clicks'] as num], Brand.orange),
                                ],
                              ),
                            const SizedBox(height: Space.xl),
                            Text('Conversion funnel', style: context.text.titleLarge),
                            const SizedBox(height: Space.md),
                            FunnelChart(stages: [('Views', t('views')), ('Contact clicks (message and WhatsApp)', clicks), ('Chats started', t('conversations'))]),
                            const SizedBox(height: Space.xl),
                            Text('Per listing', style: context.text.titleLarge),
                            const SizedBox(height: Space.md),
                            if (listings.isEmpty)
                              Text('Post a listing to see how each one performs.', style: context.text.bodyMedium?.copyWith(color: p.muted))
                            else
                              for (final l in listings) _ListingStats(l),
                            const SizedBox(height: Space.xl),
                          ]),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon});
  final String label;
  final int value;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: '$label: ${formatNumber(value)}',
      child: Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppIcon(icon, size: 20, color: p.primary),
          const SizedBox(height: Space.sm),
          Text(formatCount(value), style: context.text.headlineMedium),
          Text(label, style: context.text.bodySmall),
        ]),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(height: 10, width: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: context.text.bodySmall),
      ]);
}

class _ListingStats extends StatelessWidget {
  const _ListingStats(this.l);
  final Map<String, dynamic> l;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final repo = locator<ListingsRepository>();
    final thumb = l['thumb'] as String?;
    int n(String k) => (l[k] as num?)?.toInt() ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: Space.md),
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
      child: Row(children: [
        ClipRRect(
          borderRadius: Radii.rSm,
          child: SizedBox(height: 56, width: 56, child: thumb == null ? Container(color: p.surfaceAlt) : NetImage(imageUrl: repo.imageUrl(thumb), fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(color: p.surfaceAlt))),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
            const SizedBox(height: 2),
            Text('${formatCount(n('views'))} views  ·  ${formatCount(n('unique_viewers'))} unique  ·  ${formatCount(n('clicks'))} clicks', style: context.text.bodySmall),
            Text('${formatCount(n('favorites'))} saved  ·  ${formatCount(n('shares'))} shares  ·  ${formatCount(n('conversations'))} chats', style: context.text.bodySmall),
          ]),
        ),
      ]),
    );
  }
}
