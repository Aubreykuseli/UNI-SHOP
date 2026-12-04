import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/ui/web_back.dart';
import '../dashboard/dashboard_screen.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/offline_cache.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/skeleton.dart';
import '../../core/ui/state_message.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import '../analytics/analytics_screen.dart';
import '../billing/billing_repository.dart';
import '../billing/renew_prompt.dart';
import '../deals/sold_to_sheet.dart';
import '../home/data/listings_repository.dart';
import '../listings/listing_detail_screen.dart';
import 'post_wizard_screen.dart';
import '../../core/ui/listing_placeholder.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/realtime/topic_bus.dart';
import '../../core/ui/net_image.dart';
import '../../core/ui/sheets.dart';

/// A seller's own listings, opened from the dashboard: filter by status, edit, mark sold,
/// archive or delete. Browsing everyone's listings is the Browse tab.
class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({super.key});

  @override
  State<MyListingsScreen> createState() => _MyListingsState();
}

class _MyListingsState extends State<MyListingsScreen> {
  final _repo = locator<ListingsRepository>();
  final _scroll = ScrollController();
  late final ListingFeedController _feed = ListingFeedController(
    (after) => _repo.mine(after: after),
    cacheKey: locator<OfflineCache>().userKey('my_listings'),
    cache: locator<OfflineCache>(),
  );
  BillingSummary? _billing;
  String? _statusFilter; // null = all, otherwise active | sold | archived
  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    _feed.refresh();
    _loadBilling();
    // A listing changed (sold, hidden when the plan ends, edited elsewhere) or the plan changed.
    _live = liveRefresh({Topic.listings, Topic.billing}, () async {
      await Future.wait([_feed.refreshSilently(), _loadBilling()]);
    });
    _scroll.addListener(() {
      final pos = _scroll.position;
      if (pos.pixels >= pos.maxScrollExtent - 500) _feed.loadMore();
    });
  }

  @override
  void dispose() {
    _live.cancel();
    _scroll.dispose();
    _feed.dispose();
    super.dispose();
  }

  Future<void> _loadBilling() async {
    try {
      final s = await locator<BillingRepository>().summary();
      if (mounted) setState(() => _billing = s);
    } catch (_) {/* the banner is optional */}
  }

  Future<void> _newListing() async {
    final posted = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const PostWizardScreen()));
    if (posted == true) {
      _feed.refresh();
    }
    _loadBilling();
  }

  Future<void> _act(Listing l, String action) async {
    try {
      switch (action) {
        case 'sold':
          final sold = await showSoldToSheet(context, l);
          if (!sold) return;
        case 'archive':
          await _repo.setStatus(l.id, 'archived');
        case 'activate':
          await _repo.setStatus(l.id, 'active');
        case 'edit':
          final d = await _repo.detail(l.id);
          if (d == null || !mounted) return;
          final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PostWizardScreen(editing: d)));
          if (saved != true) return;
        case 'delete':
          final ok = await showAppSheet<bool>(
            context: context,
            builder: (c) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SheetHeading(icon: AppIcons.trash, title: 'Delete this listing?', message: '"${l.title}" and its photos will be removed. This cannot be undone.'),
                  const SizedBox(height: Space.xl),
                  SheetActions(
                    primary: AppButton(label: 'Delete', onPressed: () => Navigator.pop(c, true)),
                    secondary: AppButton(label: 'Keep it', variant: AppButtonVariant.outlined, onPressed: () => Navigator.pop(c, false)),
                  ),
                ]),
              ),
            ),
          );
          if (ok != true) return;
          await _repo.delete(l.id);
      }
      Haptic.success();
      await _feed.refresh();
    } catch (e, st) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
      reportError(e, st, where: 'listing_action');
    }
  }

  List<Listing> get _visible => _statusFilter == null ? _feed.items : [for (final l in _feed.items) if ((l.status ?? 'active') == _statusFilter) l];

  int _countOf(String? status) => status == null ? _feed.items.length : _feed.items.where((l) => (l.status ?? 'active') == status).length;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hidden = _billing != null && !_billing!.hasAccess;
    return AppScaffold(
      appBar: AppBar(
        title: Text('My listings', style: context.text.titleLarge),
        centerTitle: false,
        automaticallyImplyLeading: false,
        leading: appBarBackTo(context, label: 'Back to dashboard', onPressed: () => backToPage<DashboardScreen>(context, () => const DashboardScreen())),
        actions: [
          IconButton(
            tooltip: 'Analytics',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AnalyticsScreen())),
            icon: AppIcon(AppIcons.chart, color: p.ink),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        elevation: 0,
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        shape: RoundedRectangleBorder(borderRadius: Radii.rMd),
        onPressed: _newListing,
        icon: AppIcon(AppIcons.plus, color: p.onAccent),
        label: Text('Post a listing', style: context.text.labelLarge?.copyWith(color: p.onAccent)),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          Haptic.tap();
          await Future.wait([_feed.refresh(), _loadBilling()]);
        },
        child: ListenableBuilder(
          listenable: _feed,
          builder: (context, _) {
            final items = _visible;
            return CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (hidden) const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(Space.lg), child: RenewPrompt())),
                if (_feed.status == FeedStatus.ready && _feed.items.isNotEmpty)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 60,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
                        children: [
                          for (final f in const <(String?, String)>[(null, 'All'), ('active', 'Live'), ('sold', 'Sold'), ('archived', 'Archived')])
                            Padding(
                              padding: const EdgeInsets.only(right: Space.sm),
                              child: ChoiceChip(
                                label: Text('${f.$2}  ${formatCount(_countOf(f.$1))}'),
                                selected: _statusFilter == f.$1,
                                showCheckmark: false,
                                onSelected: (_) {
                                  Haptic.toggle();
                                  setState(() => _statusFilter = f.$1);
                                },
                                selectedColor: p.primary,
                                labelStyle: context.text.labelMedium?.copyWith(color: _statusFilter == f.$1 ? p.onPrimary : p.ink),
                                side: BorderSide(color: _statusFilter == f.$1 ? p.primary : p.border),
                                shape: RoundedRectangleBorder(borderRadius: Radii.rSm),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                switch (_feed.status) {
                  FeedStatus.loading => SliverList.builder(itemCount: 4, itemBuilder: (_, __) => const Padding(padding: EdgeInsets.all(Space.lg), child: Skeleton(height: 84))),
                  FeedStatus.error => SliverFillRemaining(hasScrollBody: false, child: StateMessage.loadFailed(what: 'your listings', onRetry: _feed.refresh)),
                  _ => _feed.items.isEmpty
                      ? SliverFillRemaining(hasScrollBody: false, child: StateMessage(icon: AppIcons.tag, title: 'No listings yet', message: 'Post your first product or service. It takes about two minutes.', actionLabel: 'Post a listing', onAction: _newListing))
                      : items.isEmpty
                          ? SliverFillRemaining(hasScrollBody: false, child: StateMessage(icon: AppIcons.search, title: 'Nothing here', message: 'You have no listings with this status.', actionLabel: 'Show all', onAction: () => setState(() => _statusFilter = null)))
                          : SliverList.separated(
                              itemCount: items.length,
                              separatorBuilder: (_, __) => const Divider(),
                              itemBuilder: (_, i) => _Row(listing: items[i], hidden: hidden, onAction: _act),
                            ),
                },
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.listing, required this.hidden, required this.onAction});
  final Listing listing;
  final bool hidden;
  final Future<void> Function(Listing, String) onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final repo = locator<ListingsRepository>();
    final thumb = listing.thumbPaths.isEmpty ? null : listing.thumbPaths.first;
    final status = listing.status ?? 'active';
    final disabled = status == 'active' && hidden;
    final (label, color) = disabled
        ? ('Hidden: plan ended', p.error)
        : switch (status) {
            'active' => ('Live', p.success),
            'sold' => ('Sold', p.muted),
            _ => ('Archived', p.muted),
          };
    return Semantics(
      button: true,
      label: '${listing.title}, $label',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ListingDetailScreen(listingId: listing.id))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
          child: Row(children: [
            ClipRRect(
              borderRadius: Radii.rSm,
              child: SizedBox(
                height: 64,
                width: 64,
                child: thumb == null ? const ListingImagePlaceholder() : NetImage(imageUrl: repo.imageUrl(thumb), fit: BoxFit.cover, errorWidget: (_, __, ___) => const ListingImagePlaceholder()),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(listing.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                Text(listing.price == null ? 'Price on request' : formatMwk(listing.price!), style: context.text.labelLarge?.copyWith(color: p.link)),
                Text('$label  ·  ${timeAgo(listing.createdAt)}', style: context.text.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w700)),
              ]),
            ),
            PopupMenuButton<String>(
              tooltip: 'Listing actions',
              icon: AppIcon(AppIcons.more, color: p.ink),
              onSelected: (a) => onAction(listing, a),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                if (status == 'active') const PopupMenuItem(value: 'sold', child: Text('Mark as sold')),
                if (status == 'active') const PopupMenuItem(value: 'archive', child: Text('Archive')),
                if (status != 'active') const PopupMenuItem(value: 'activate', child: Text('Make live again')),
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}
