import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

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
import '../auth/presentation/auth_helpers.dart';
import '../auth/presentation/registration/registration_controller.dart';
import '../auth/presentation/registration/registration_screen.dart';
import '../billing/billing_repository.dart';
import '../billing/renew_prompt.dart';
import '../home/data/listings_repository.dart';
import '../home/presentation/top_bar_actions.dart';
import '../listings/listing_detail_screen.dart';
import 'post_wizard_screen.dart';

/// The Post tab. Buyers are offered the seller setup; sellers manage their listings here.
class PostTab extends StatelessWidget {
  const PostTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final isSeller = session.profile?.isSeller ?? false;
        if (!session.signedIn) {
          return SafeArea(
            child: StateMessage(
              icon: AppIcons.store,
              title: 'Your listings live here',
              message: 'Sign in or create an account to post and manage your listings.',
              actionLabel: 'Sign in',
              onAction: () => requireAuth(context, reason: 'Sign in to post and manage your listings.'),
            ),
          );
        }
        if (!isSeller) {
          return SafeArea(
            child: StateMessage(
              icon: AppIcons.store,
              title: 'Selling is for seller accounts',
              message: 'Set up your seller profile to post products and services. You keep your buyer access.',
              actionLabel: 'Become a seller',
              onAction: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.sellerUpgrade))),
            ),
          );
        }
        return const _MyListings();
      },
    );
  }
}

class _MyListings extends StatefulWidget {
  const _MyListings();

  @override
  State<_MyListings> createState() => _MyListingsState();
}

class _MyListingsState extends State<_MyListings> {
  final _repo = locator<ListingsRepository>();
  final _scroll = ScrollController();
  late final ListingFeedController _feed = ListingFeedController(
    (after) => _repo.mine(after: after),
    cacheKey: locator<OfflineCache>().userKey('my_listings'),
    cache: locator<OfflineCache>(),
  );
  BillingSummary? _billing;

  @override
  void initState() {
    super.initState();
    _feed.refresh();
    _loadBilling();
    _scroll.addListener(() {
      final pos = _scroll.position;
      if (pos.pixels >= pos.maxScrollExtent - 500) _feed.loadMore();
    });
  }

  @override
  void dispose() {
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
          await _repo.setStatus(l.id, 'sold');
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
          final ok = await showModalBottomSheet<bool>(
            context: context,
            builder: (c) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Delete this listing?', style: c.text.headlineSmall),
                  const SizedBox(height: Space.sm),
                  Text('"${l.title}" and its photos will be removed. This cannot be undone.', style: c.text.bodyLarge?.copyWith(color: c.palette.muted)),
                  const SizedBox(height: Space.xl),
                  AppButton(label: 'Delete', onPressed: () => Navigator.pop(c, true)),
                  const SizedBox(height: Space.md),
                  AppButton(label: 'Keep it', variant: AppButtonVariant.outlined, onPressed: () => Navigator.pop(c, false)),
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

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hidden = _billing != null && !_billing!.hasAccess;
    return Scaffold(
      appBar: AppBar(
        title: Text('Listings', style: context.text.titleLarge),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: 'Analytics',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AnalyticsScreen())),
            icon: AppIcon(AppIcons.chart, color: p.ink),
          ),
          const TopBarActions(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        elevation: 0,
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        shape: RoundedRectangleBorder(borderRadius: Radii.rMd),
        onPressed: _newListing,
        icon: AppIcon(AppIcons.plus, color: p.onAccent),
        label: Text('New listing', style: context.text.labelLarge?.copyWith(color: p.onAccent)),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          Haptic.tap();
          await Future.wait([_feed.refresh(), _loadBilling()]);
        },
        child: ListenableBuilder(
          listenable: _feed,
          builder: (context, _) => CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (hidden) const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(Space.lg), child: RenewPrompt())),
              switch (_feed.status) {
                FeedStatus.loading => SliverList.builder(itemCount: 4, itemBuilder: (_, __) => const Padding(padding: EdgeInsets.all(Space.lg), child: Skeleton(height: 84))),
                FeedStatus.error => SliverFillRemaining(hasScrollBody: false, child: StateMessage(icon: AppIcons.wifiOff, title: 'Could not load your listings', message: 'Check your connection and try again.', actionLabel: 'Try again', onAction: _feed.refresh)),
                _ => _feed.items.isEmpty
                    ? SliverFillRemaining(hasScrollBody: false, child: StateMessage(icon: AppIcons.store, title: 'No listings yet', message: 'Post your first product or service. It takes about two minutes.', actionLabel: 'Create a listing', onAction: _newListing))
                    : SliverList.separated(
                        itemCount: _feed.items.length,
                        separatorBuilder: (_, __) => const Divider(),
                        itemBuilder: (_, i) => _Row(listing: _feed.items[i], hidden: hidden, onAction: _act),
                      ),
              },
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          ),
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
                child: thumb == null ? Container(color: p.surfaceAlt, child: AppIcon(AppIcons.image, color: p.muted)) : CachedNetworkImage(imageUrl: repo.imageUrl(thumb), fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(color: p.surfaceAlt)),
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
