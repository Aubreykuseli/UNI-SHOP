import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/ui/web_back.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/charts.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/skeleton.dart';
import '../../core/ui/state_message.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import '../analytics/analytics_screen.dart';
import '../auth/data/models.dart';
import '../auth/presentation/registration/registration_controller.dart';
import '../auth/presentation/registration/registration_screen.dart';
import '../auth/presentation/registration/user_avatar.dart';
import '../billing/billing_repository.dart';
import '../billing/billing_screen.dart';
import '../home/data/listings_repository.dart';
import '../listings/listing_detail_screen.dart';
import '../posting/my_listings_screen.dart';
import '../posting/post_wizard_screen.dart';
import '../profile/presentation/verification_screen.dart';
import '../../core/ui/listing_placeholder.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/realtime/topic_bus.dart';
import '../../core/ui/net_image.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/config/app_config.dart';

/// The seller dashboard: how listings are doing this period against the one before,
/// the state of the account (plan, verification, reputation) and the shortcuts a seller needs.
/// Everything comes from one database call (seller_dashboard) and refreshes every few seconds.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _client = locator<SupabaseClient>();
  int _days = 30;
  Map<String, dynamic>? _data;
  BillingSummary? _billing;
  bool _loading = true;
  bool _error = false;
  Timer? _timer;
  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    _load();
    // Counters (views, contact clicks, saves, chats, shares) refresh every few seconds while the dashboard is open;
    // everything else the moment it changes.
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true, withBilling: false));
    _live = liveRefresh({Topic.listings, Topic.billing, Topic.deals, Topic.reviews}, () => _load(silent: true));
  }

  @override
  void dispose() {
    _live.cancel();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false, bool withBilling = true}) async {
    if (!(session.profile?.isSeller ?? false)) return;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    try {
      final res = await _client.rpc('seller_dashboard', params: {'p_days': _days});
      BillingSummary? billing;
      try {
        if (withBilling) billing = await locator<BillingRepository>().summary();
      } catch (_) {/* the plan card is optional */}
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(res as Map);
        _billing = billing ?? _billing;
        _loading = false;
      });
    } catch (e, st) {
      reportError(e, st, where: 'dashboard');
      if (mounted && !silent) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  void _push(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _newListing() async {
    final posted = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const PostWizardScreen()));
    if (posted == true) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final profile = session.profile;
        final isSeller = profile?.isSeller ?? false;
        return AppScaffold(
          appBar: AppBar(
            title: Text('Dashboard', style: context.text.titleLarge),
            centerTitle: false,
            automaticallyImplyLeading: false,
        leading: appBarBack(context),
          ),
          body: SafeArea(
            child: !isSeller || profile == null
                ? StateMessage(
                    icon: AppIcons.store,
                    title: 'The dashboard is for sellers',
                    message: 'Set up your seller profile to see views, contact clicks and how your listings perform. You keep your buyer access.',
                    actionLabel: 'Become a seller',
                    onAction: () => _push(const RegistrationScreen(mode: WizardMode.sellerUpgrade)),
                  )
                : RefreshIndicator(
                    onRefresh: () async {
                      Haptic.tap();
                      await _load(silent: true);
                    },
                    child: _loading
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(Space.lg),
                            children: [
                              const Skeleton(height: 72),
                              const SizedBox(height: Space.md),
                              const Skeleton(height: 190),
                              const SizedBox(height: Space.md),
                              const Skeleton(height: 220),
                            ],
                          )
                        : _error || _data == null
                            ? ScrollableCenter(child: StateMessage.loadFailed(what: 'your dashboard', onRetry: _load))
                            : _content(context, profile, _data!),
                  ),
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, Profile profile, Map<String, dynamic> d) {
    final p = context.palette;
    Map<String, dynamic> map(String k) => Map<String, dynamic>.from((d[k] as Map?) ?? const {});
    final cur = map('current');
    final prev = map('previous');
    final listings = map('listings');
    int n(Map<String, dynamic> m, String k) => (m[k] as num?)?.toInt() ?? 0;
    final series = ((d['series'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final top = ((d['top'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final labels = [for (final s in series) (s['day'] as String).substring(5)];
    final noActivity = n(cur, 'views') == 0 && n(cur, 'contacts') == 0 && n(cur, 'favorites') == 0;
    final firstName = profile.displayName.split(' ').first;

    final kpis = <_KpiData>[
      _KpiData('Views', AppIcons.eyeStat, n(cur, 'views'), n(prev, 'views')),
      _KpiData('Unique viewers', AppIcons.user, n(cur, 'unique_viewers'), n(prev, 'unique_viewers')),
      _KpiData('Contact clicks', AppIcons.message, n(cur, 'contacts'), n(prev, 'contacts')),
      _KpiData('Saved', AppIcons.heart, n(cur, 'favorites'), n(prev, 'favorites')),
      _KpiData('Chats started', AppIcons.send, n(cur, 'conversations'), n(prev, 'conversations')),
      _KpiData('Shares', AppIcons.share, n(cur, 'shares'), n(prev, 'shares')),
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        ContentWidth(
          maxWidth: 720,
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Header
            Row(children: [
              UserAvatar(name: profile.displayName, path: profile.avatarPath, size: 56),
              const SizedBox(width: Space.lg),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Hello, $firstName', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.headlineSmall),
                  Text('Here is how your listings are doing.', style: context.text.bodyMedium?.copyWith(color: p.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: Space.lg),
            // Period
            Wrap(spacing: Space.sm, children: [
              for (final r in const [7, 30, 90])
                ChoiceChip(
                  label: Text('Last $r days'),
                  selected: _days == r,
                  showCheckmark: false,
                  onSelected: (_) {
                    Haptic.toggle();
                    setState(() => _days = r);
                    _load();
                  },
                  selectedColor: p.primary,
                  labelStyle: context.text.labelMedium?.copyWith(color: _days == r ? p.onPrimary : p.ink),
                  side: BorderSide(color: _days == r ? p.primary : p.border),
                  shape: RoundedRectangleBorder(borderRadius: Radii.rSm),
                ),
            ]),
            const SizedBox(height: Space.lg),
            // KPIs
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth >= 560 ? 3 : 2;
              final w = (c.maxWidth - Space.md * (cols - 1)) / cols;
              return Wrap(spacing: Space.md, runSpacing: Space.md, children: [for (final k in kpis) SizedBox(width: w, child: _Kpi(k))]);
            }),
            const SizedBox(height: Space.sm),
            Text('Change is measured against the previous $_days days.', style: context.text.bodySmall?.copyWith(color: p.muted)),
            const SizedBox(height: Space.xl),

            // Activity chart
            _SectionTitle('Daily activity', trailing: TextButton(onPressed: () => _push(const AnalyticsScreen()), child: const Text('Detailed analytics'))),
            const SizedBox(height: Space.xs),
            Wrap(spacing: Space.lg, runSpacing: Space.xs, children: [
              _Legend(color: p.primary, label: 'Views'),
              _Legend(color: Brand.orange, label: 'Contact clicks'),
              _Legend(color: p.success, label: 'Saved'),
            ]),
            const SizedBox(height: Space.md),
            if (noActivity)
              _Card(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('No activity yet. Views, contact clicks and saves show up here as students open your listings.', style: context.text.bodyMedium?.copyWith(color: p.muted)),
                  const SizedBox(height: Space.lg),
                  AppButton(
                    label: 'Share your shop',
                    variant: AppButtonVariant.outlined,
                    leading: AppIcon(AppIcons.share, size: 18, color: p.ink),
                    onPressed: () => Share.share('${profile.displayName} on UNI-SHOP: ${AppConfig.profileBaseUrl}/${profile.id}'),
                  ),
                ]),
              )
            else
              _Card(
                child: LineChart(
                  labels: labels,
                  series: [
                    ChartSeries('Views', [for (final s in series) (s['views'] as num?) ?? 0], p.primary),
                    ChartSeries('Contact clicks', [for (final s in series) (s['contacts'] as num?) ?? 0], Brand.orange),
                    ChartSeries('Saved', [for (final s in series) (s['favorites'] as num?) ?? 0], p.success),
                  ],
                ),
              ),
            const SizedBox(height: Space.xl),

            // Listings overview
            const _SectionTitle('Your listings'),
            const SizedBox(height: Space.md),
            _Card(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: _MiniStat(label: 'Live', value: n(listings, 'active'), color: p.success)),
                  Expanded(child: _MiniStat(label: 'Sold', value: n(listings, 'sold'), color: p.ink)),
                  Expanded(child: _MiniStat(label: 'Archived', value: n(listings, 'archived'), color: p.muted)),
                ]),
                const SizedBox(height: Space.lg),
                _SplitBar(products: n(listings, 'products'), services: n(listings, 'services')),
                const SizedBox(height: Space.lg),
                Row(children: [
                  Expanded(child: AppButton(label: 'My listings', compact: true, variant: AppButtonVariant.outlined, onPressed: () => _push(const MyListingsScreen()))),
                  const SizedBox(width: Space.md),
                  Expanded(child: AppButton(label: 'New listing', compact: true, leading: AppIcon(AppIcons.plus, size: 20, color: p.onAccent), onPressed: _newListing)),
                ]),
              ]),
            ),
            const SizedBox(height: Space.xl),

            // Top listings
            const _SectionTitle('Top listings'),
            const SizedBox(height: Space.md),
            if (top.isEmpty)
              Text('Post a listing to see how each one performs.', style: context.text.bodyMedium?.copyWith(color: p.muted))
            else
              for (final l in top) _TopListing(l, onOpen: () => _push(ListingDetailScreen(listingId: l['id'] as String))),
            const SizedBox(height: Space.xl),

            // Account health
            const _SectionTitle('Account'),
            const SizedBox(height: Space.md),
            _PlanCard(billing: _billing, onTap: () => _push(const BillingScreen())),
            const SizedBox(height: Space.md),
            _VerificationCard(status: profile.verification, onTap: () => _push(const VerificationScreen())),
            const SizedBox(height: Space.md),
            _ReputationCard(
              average: (d['rating_avg'] as num?)?.toDouble() ?? 0,
              reviews: (d['rating_count'] as num?)?.toInt() ?? 0,
              recommendations: (d['recommend_count'] as num?)?.toInt() ?? 0,
            ),
          ]),
        ),
      ],
    );
  }
}

class _KpiData {
  const _KpiData(this.label, this.icon, this.value, this.previous);
  final String label;
  final String icon;
  final int value;
  final int previous;
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.k);
  final _KpiData k;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final delta = formatDelta(k.value, k.previous);
    final color = delta == null || k.value == k.previous ? p.muted : (k.value > k.previous ? p.success : p.error);
    return Semantics(
      label: '${k.label}: ${formatNumber(k.value)}${delta == null ? '' : ', $delta compared with the previous period'}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppIcon(k.icon, size: 20, color: p.primary),
          const SizedBox(height: Space.sm),
          Text(formatCount(k.value), style: context.text.headlineMedium),
          Text(k.label, style: context.text.bodySmall),
          const SizedBox(height: Space.xs),
          SizedBox(
            height: 18,
            child: delta == null ? null : Text(delta, style: context.text.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Semantics(header: true, child: Text(title, style: context.text.titleLarge))),
        if (trailing != null) trailing!,
      ]);
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: context.palette.border)),
        child: child,
      );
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

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$label: ${formatNumber(value)}',
        excludeSemantics: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(formatCount(value), style: context.text.headlineMedium?.copyWith(color: color)),
          Text(label, style: context.text.bodySmall),
        ]),
      );
}

/// Products against services as one flat bar with a count for each side.
class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.products, required this.services});
  final int products;
  final int services;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final total = products + services;
    return Semantics(
      label: '${countLabel(products, 'product')} and ${countLabel(services, 'service')}',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            height: 10,
            child: total == 0
                ? Container(color: p.surfaceAlt)
                : Row(children: [
                    if (products > 0) Expanded(flex: products, child: Container(color: p.primary)),
                    if (products > 0 && services > 0) const SizedBox(width: 2),
                    if (services > 0) Expanded(flex: services, child: Container(color: Brand.orange)),
                  ]),
          ),
        ),
        const SizedBox(height: Space.sm),
        Row(children: [
          _Legend(color: p.primary, label: countLabel(products, 'product')),
          const SizedBox(width: Space.lg),
          _Legend(color: Brand.orange, label: countLabel(services, 'service')),
        ]),
      ]),
    );
  }
}

class _TopListing extends StatelessWidget {
  const _TopListing(this.l, {required this.onOpen});
  final Map<String, dynamic> l;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final repo = locator<ListingsRepository>();
    final thumb = l['thumb'] as String?;
    int n(String k) => (l[k] as num?)?.toInt() ?? 0;
    final isService = l['type'] == 'service';
    final price = l['price'] as num?;
    return Semantics(
      button: true,
      label: '${l['title']}, ${countLabel(n('views'), 'view')}, ${countLabel(n('contacts'), 'contact click')}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: onOpen,
        child: Container(
          margin: const EdgeInsets.only(bottom: Space.md),
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
          child: Row(children: [
            ClipRRect(
              borderRadius: Radii.rSm,
              child: SizedBox(
                height: 56,
                width: 56,
                child: thumb == null
                    ? const ListingImagePlaceholder()
                    : NetImage(imageUrl: repo.imageUrl(thumb), fit: BoxFit.cover, errorWidget: (_, __, ___) => const ListingImagePlaceholder()),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                Text(
                  '${isService ? 'Service' : 'Product'}  ·  ${price == null ? 'Price on request' : formatMwk(price)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(color: p.muted),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatCount(n('views'))} views  ·  ${formatCount(n('contacts'))} contact clicks  ·  ${formatCount(n('favorites'))} saved',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ]),
            ),
            AppIcon(AppIcons.chevronRight, color: p.muted),
          ]),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.icon, required this.iconColor, required this.title, required this.message, this.actionLabel, this.onTap});
  final String icon;
  final Color iconColor;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
      child: Row(children: [
        AppIcon(icon, size: 28, color: iconColor),
        const SizedBox(width: Space.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.text.titleMedium),
            const SizedBox(height: 2),
            Text(message, style: context.text.bodySmall),
            if (actionLabel != null) ...[
              const SizedBox(height: Space.xs),
              Text(actionLabel!, style: context.text.labelLarge?.copyWith(color: p.link)),
            ],
          ]),
        ),
        if (onTap != null) AppIcon(AppIcons.chevronRight, color: p.muted),
      ]),
    );
    if (onTap == null) return card;
    return Semantics(
      button: true,
      label: '$title. $message',
      excludeSemantics: true,
      child: InkWell(borderRadius: Radii.rMd, onTap: onTap, child: card),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.billing, required this.onTap});
  final BillingSummary? billing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final b = billing;
    if (b == null) {
      return _StatusCard(icon: AppIcons.card, iconColor: p.muted, title: 'Billing and plans', message: 'See your plan, payments and renewal.', actionLabel: 'Open billing', onTap: onTap);
    }
    final (title, message, color) = switch (b.status) {
      'active' => ('Plan active', b.periodEnd == null ? 'Post as many listings as you like.' : 'Paid until ${shortDate(b.periodEnd!)}.', p.success),
      'past_due' => ('Payment overdue', 'Renew now to keep all your listings live.', p.error),
      _ => ('Free plan', '${b.liveListings} of ${b.freeLimit} free live listings used.', b.canPost ? p.link : p.error),
    };
    return _StatusCard(icon: AppIcons.card, iconColor: color, title: title, message: message, actionLabel: b.status == 'active' ? 'Billing and plans' : (b.canPost ? 'Get more listings' : 'Choose a plan'), onTap: onTap);
  }
}

class _VerificationCard extends StatelessWidget {
  const _VerificationCard({required this.status, required this.onTap});
  final VerificationStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return switch (status) {
      VerificationStatus.verified => _StatusCard(icon: AppIcons.shieldCheck, iconColor: p.success, title: 'Verified seller', message: 'Buyers see your verified badge on every listing.'),
      VerificationStatus.pending => _StatusCard(icon: AppIcons.clock, iconColor: p.link, title: 'Verification under review', message: 'We will send you an alert as soon as it is decided.'),
      VerificationStatus.rejected => _StatusCard(icon: AppIcons.alert, iconColor: p.error, title: 'Verification not approved', message: 'Submit clearer photos to try again.', actionLabel: 'Try again', onTap: onTap),
      VerificationStatus.notVerified => _StatusCard(icon: AppIcons.shieldCheck, iconColor: p.muted, title: 'Get your verified badge', message: 'Verified sellers earn more trust and more messages.', actionLabel: 'Verify your identity', onTap: onTap),
    };
  }
}

class _ReputationCard extends StatelessWidget {
  const _ReputationCard({required this.average, required this.reviews, required this.recommendations});
  final double average;
  final int reviews;
  final int recommendations;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return _Card(
      child: Row(children: [
        AppIcon(AppIcons.star, size: 28, color: Brand.orange, filled: reviews > 0),
        const SizedBox(width: Space.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(reviews == 0 ? 'No reviews yet' : '${average.toStringAsFixed(1)} from ${countLabel(reviews, 'review')}', style: context.text.titleMedium),
            const SizedBox(height: 2),
            Text(
              recommendations == 0 ? 'Good service earns reviews and recommendations.' : 'Recommended by ${countLabel(recommendations, 'student')}.',
              style: context.text.bodySmall?.copyWith(color: p.muted),
            ),
          ]),
        ),
      ]),
    );
  }
}
