import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/services/offline_cache.dart';
import '../../../core/services/recently_viewed.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/ui/new_listings_pill.dart';
import '../../../core/ui/skeleton.dart';
import '../../auth/data/catalog_repository.dart';
import '../../auth/data/models.dart';
import '../../listings/search_screen.dart';
import '../../listings/university_filter.dart';
import 'top_bar_actions.dart';
import '../../profile/presentation/verification_screen.dart';
import '../data/hero_listing.dart';
import '../data/top_seller.dart';
import '../data/listings_repository.dart';
import 'category_counts.dart';
import 'category_rail.dart';
import 'hero_carousel.dart';
import 'home_sections.dart';
import 'listing_card.dart';
import 'listing_grid.dart';
import '../../../core/ui/network_banner.dart';
import '../../../core/realtime/topic_bus.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key, this.active = true});

  /// False while another bottom tab is selected, so the hero carousel stops advancing.
  final bool active;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final _repo = locator<ListingsRepository>();
  ListingFilters _filters = const ListingFilters();
  late final ListingFeedController _feed = ListingFeedController(
    (after) => _repo.search(_filters, after: after),
    cacheKey: 'home_latest', // only the unfiltered first page is worth saving; filtered loads fall back to it
    cache: locator<OfflineCache>(),
  );
  final _scroll = ScrollController();
  bool _showTop = false;
  late Future<List<Category>> _categories = locator<CatalogRepository>().categories();
  late Future<List<Listing>> _newest = _row('home_newest', () => _repo.search(const ListingFilters(), limit: 10));
  late Future<List<Listing>> _trendingServices = _row('home_trending_services', () => _repo.search(const ListingFilters(sort: SortOrder.popular, type: 'service'), limit: 10));
  late Future<List<Listing>> _trendingProducts = _row('home_trending_products', () => _repo.search(const ListingFilters(sort: SortOrder.popular, type: 'product'), limit: 10));
  late Future<List<TopSeller>> _topSellers = _sellers();
  late Future<List<Listing>> _recent = Future.value(RecentlyViewed.read());
  late Future<List<HeroListing>> _hero = _loadHero();
  Future<List<Listing>>? _campus;
  late final LiveSubscription _liveListings;
  late final LiveSubscription _liveCatalog;
  late Future<CategoryCounts> _counts = CategoryCounts.load(_repo, collegeId: _filters.collegeId);

  @override
  void initState() {
    super.initState();
    _feed.refresh();
    _scroll.addListener(() {
      final pos = _scroll.position;
      if (pos.pixels >= pos.maxScrollExtent - 600) _feed.loadMore();
      final show = pos.pixels > 700;
      if (show != _showTop) setState(() => _showTop = show);
      // Reading further down: new results wait behind the "New listings" chip instead of moving the cards.
      _feed.holdUpdates = pos.pixels > 300;
      if (!_feed.holdUpdates && _feed.hasStaged) _feed.applyStaged();
    });
    // Live: the server tells us when listings, categories or favourites change; everything below
    // reloads quietly, keeping what is on screen until the new data arrives.
    _liveListings = liveRefresh({Topic.listings, Topic.favorites}, _onLiveListings, every: const Duration(seconds: 8));
    _liveCatalog = liveRefresh({Topic.catalog}, _onLiveCatalog);
    session.addListener(_onSession);
    RecentlyViewed.changes.addListener(_onRecentChanged);
    _loadCampus();
  }

  @override
  void dispose() {
    _liveListings.cancel();
    _liveCatalog.cancel();
    session.removeListener(_onSession);
    RecentlyViewed.changes.removeListener(_onRecentChanged);
    _scroll.dispose();
    _feed.dispose();
    super.dispose();
  }

  void _onSession() {
    _loadCampus();
    _recent = Future.value(RecentlyViewed.read()); // saved per person, so it changes on sign in and sign out
    if (mounted) setState(() {});
  }

  /// A listing was opened (or the list cleared): refresh the Recently viewed row.
  void _onRecentChanged() {
    if (mounted) setState(() => _recent = Future.value(RecentlyViewed.read()));
  }

  /// A Home row that keeps its last result on the phone: online it refreshes the copy, offline it shows the copy.
  Future<List<Listing>> _row(String key, Future<List<Listing>> Function() load) async {
    final cache = locator<OfflineCache>();
    try {
      final rows = await load();
      cache.put(key, [for (final l in rows) l.toMap()]);
      return rows;
    } catch (e) {
      final saved = cache.list(key);
      if (saved != null) {
        try {
          return saved.map(Listing.fromMap).toList();
        } catch (_) {/* fall through */}
      }
      rethrow;
    }
  }

  Future<List<TopSeller>> _sellers() async {
    final cache = locator<OfflineCache>();
    try {
      final rows = await _repo.topSellers();
      cache.put('home_top_sellers', [for (final s in rows) s.toMap()]);
      return rows;
    } catch (e) {
      final saved = cache.list('home_top_sellers');
      if (saved != null) return saved.map(TopSeller.fromMap).toList();
      rethrow;
    }
  }

  /// Five trending listings (most popular order, products and services mixed) for the hero carousel.
  /// Follows the college and category filters. The unfiltered result is saved for offline use.
  Future<List<HeroListing>> _loadHero() async {
    final unfiltered = _filters.collegeId == null && _filters.categoryId == null;
    final cache = locator<OfflineCache>();
    try {
      final picked = pickHeroMix(await _repo.heroCandidates(collegeId: _filters.collegeId, categoryId: _filters.categoryId));
      if (unfiltered && picked.isNotEmpty) cache.put('home_hero', [for (final h in picked) h.toMap()]);
      return picked;
    } catch (e) {
      debugPrint('[hero] load failed: ${e.runtimeType}: $e');
      final saved = unfiltered ? cache.list('home_hero') : null;
      if (saved != null && saved.isNotEmpty) return saved.map(HeroListing.fromMap).toList();
      return const [];
    }
  }

  void _loadCampus() {
    final cid = session.profile?.collegeId;
    _campus = cid == null ? null : _row(locator<OfflineCache>().userKey('home_campus'), () => _repo.search(ListingFilters(collegeId: cid), limit: 10));
  }

  void _onLiveListings() {
    if (!mounted) return;
    _feed.refreshSilently();
    setState(() {
      _counts = CategoryCounts.load(_repo, collegeId: _filters.collegeId);
      _newest = _row('home_newest', () => _repo.search(const ListingFilters(), limit: 10));
      _trendingServices = _row('home_trending_services', () => _repo.search(const ListingFilters(sort: SortOrder.popular, type: 'service'), limit: 10));
      _trendingProducts = _row('home_trending_products', () => _repo.search(const ListingFilters(sort: SortOrder.popular, type: 'product'), limit: 10));
      _topSellers = _sellers();
      _hero = _loadHero();
      _loadCampus();
    });
  }

  void _onLiveCatalog() {
    if (!mounted) return;
    setState(() {
      _categories = locator<CatalogRepository>().categories(refresh: true);
      _counts = CategoryCounts.load(_repo, collegeId: _filters.collegeId);
    });
  }

  Future<void> _refreshAll() async {
    Haptic.tap();
    setState(() {
      _categories = locator<CatalogRepository>().categories(refresh: true);
      _counts = CategoryCounts.load(_repo, collegeId: _filters.collegeId);
      _newest = _row('home_newest', () => _repo.search(const ListingFilters(), limit: 10));
      _trendingServices = _row('home_trending_services', () => _repo.search(const ListingFilters(sort: SortOrder.popular, type: 'service'), limit: 10));
      _trendingProducts = _row('home_trending_products', () => _repo.search(const ListingFilters(sort: SortOrder.popular, type: 'product'), limit: 10));
      _topSellers = _sellers();
      _recent = Future.value(RecentlyViewed.read());
      _hero = _loadHero();
      _loadCampus();
    });
    await _feed.refresh();
  }

  void _openSearch([ListingFilters? f, String? title]) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => SearchScreen(initial: f ?? const ListingFilters(), title: title, autofocus: f == null)));

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      floatingActionButton: _showTop
          ? FloatingActionButton.small(
              tooltip: 'Back to top',
              elevation: 0,
              backgroundColor: p.accent,
              foregroundColor: p.onAccent,
              shape: RoundedRectangleBorder(borderRadius: Radii.rMd),
              onPressed: () {
                Haptic.tap();
                _scroll.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
              },
              child: AppIcon(AppIcons.arrowUp, color: p.onAccent),
            )
          : null,
      body: SafeArea(
        bottom: false,
        // The top bar sits outside the scrolling list so it stays in place.
        child: Column(children: [
          Container(
            decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border))),
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.xs, Space.sm),
            child: Row(children: [
              const Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: BrandLockup(markHeight: 32, fontSize: 22))),
              const Spacer(),
              TopBarActions(showSearch: true, onSearch: _openSearch),
            ]),
          ),
          const NetworkBanner(),
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              RefreshIndicator(
          color: p.primary,
          onRefresh: _refreshAll,
          child: ListenableBuilder(
            listenable: Listenable.merge([_feed, session]),
            builder: (context, _) {
              final profile = session.profile;
              final needsVerification = profile != null &&
                  profile.isSeller &&
                  (profile.verification == VerificationStatus.notVerified || profile.verification == VerificationStatus.rejected);
              final allCategories = _filters.categoryId == null && _filters.collegeId == null;
              return CustomScrollView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 0),
                      child: FutureBuilder<List<HeroListing>>(
                        future: _hero,
                        builder: (context, snap) {
                          if (!snap.hasData && snap.connectionState != ConnectionState.done) return const HeroCarouselSkeleton();
                          final items = snap.data ?? const <HeroListing>[];
                          if (items.isEmpty) return const SizedBox.shrink();
                          return HeroCarousel(key: ValueKey(items.map((e) => e.listing.id).join(',')), items: items, active: widget.active);
                        },
                      ),
                    ),
                  ),
                  if (!session.signedIn)
                    const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 0), child: WelcomeStrip())),
                  SliverToBoxAdapter(
                    child: FutureBuilder<List<Category>>(
                      future: _categories,
                      builder: (context, snap) {
                        // If categories cannot load, the row simply stays hidden. Pull down to try again.
                        if (snap.hasError) return const SizedBox(height: Space.sm);
                        final cats = snap.data ?? const <Category>[];
                        return FutureBuilder<CategoryCounts>(
                          future: _counts,
                          builder: (context, countSnap) {
                            final counts = countSnap.data;
                            if (counts == null || cats.isEmpty) return const SizedBox(height: 64);
                            return CategoryRail(
                              items: railItems(cats, counts, selectedId: _filters.categoryId),
                              selectedId: _filters.categoryId,
                              onSelected: (it) {
                                _filters = _filters.copyWith(categoryId: it.id, categoryName: it.id == null ? null : it.label);
                                _hero = _loadHero();
                                _feed.refresh();
                              },
                            );
                          },
                        );
                      },
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 0),
                      child: UniversityFilterField(
                        collegeId: _filters.collegeId,
                        collegeName: _filters.collegeName,
                        onChanged: (c) {
                          _filters = _filters.copyWith(collegeId: c?.id, collegeName: c?.name, campusId: null, campusName: null);
                          _counts = CategoryCounts.load(_repo, collegeId: c?.id);
                          _hero = _loadHero();
                          _feed.refresh();
                        },
                      ),
                    ),
                  ),
                  if (needsVerification)
                    SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.lg), child: _VerifyCta(rejected: profile.verification == VerificationStatus.rejected))),
                  if (allCategories) ...[
                    _Section(
                      title: 'Trending services',
                      future: _trendingServices,
                      onSeeAll: () => _openSearch(const ListingFilters(sort: SortOrder.popular, type: 'service'), 'Trending services'),
                    ),
                    _Section(
                      title: 'Trending products',
                      future: _trendingProducts,
                      onSeeAll: () => _openSearch(const ListingFilters(sort: SortOrder.popular, type: 'product'), 'Trending products'),
                    ),
                    TopSellersSection(future: _topSellers),
                    if (_campus != null && profile != null && profile.collegeName != null)
                      _Section(
                        title: 'Recommended for ${profile.collegeName!.split(' ').length > 3 ? 'your campus' : profile.collegeName!}',
                        future: _campus!,
                        onSeeAll: () => _openSearch(ListingFilters(collegeId: profile.collegeId, collegeName: profile.collegeName)),
                      ),
                    _Section(title: 'New arrivals', future: _newest, onSeeAll: () => _openSearch(const ListingFilters(), 'New arrivals')),
                    _Section(title: 'Recently viewed', future: _recent, actionLabel: 'Clear', onSeeAll: RecentlyViewed.clear),
                    if (profile != null && !profile.isSeller)
                      const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, 0), child: StartSellingCard())),
                    SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.md), child: Text('Latest listings', style: context.text.titleLarge))),
                  ],
                  ListingSlivers(
                    feed: _feed,
                    searching: !allCategories,
                    onClearFilters: () {
                      _filters = const ListingFilters();
                      _counts = CategoryCounts.load(_repo);
                      _hero = _loadHero();
                      _feed.refresh();
                    },
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
                ],
              );
            },
          ),
            ),
              NewListingsPill(
                feed: _feed,
                onTap: () {
                  _feed.applyStaged();
                  _scroll.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
                },
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.future, required this.onSeeAll, this.actionLabel = 'See all'});
  final String title;
  final Future<List<Listing>> future;
  final VoidCallback onSeeAll;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: FutureBuilder<List<Listing>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError || (snap.connectionState == ConnectionState.done && (snap.data ?? []).isEmpty)) return const SizedBox.shrink();
          final items = snap.data;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.sm, 0),
                child: Row(children: [
                  Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleLarge)),
                  TextButton(onPressed: onSeeAll, child: Text(actionLabel)),
                ]),
              ),
              ListingRail(items: items),
            ],
          );
        },
      ),
    );
  }
}

class _VerifyCta extends StatelessWidget {
  const _VerifyCta({required this.rejected});
  final bool rejected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: 'Verify your identity',
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VerificationScreen())),
        child: Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.accent, width: 1.5)),
          child: Row(children: [
            AppIcon(AppIcons.shieldCheck, size: 28, color: p.link),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rejected ? 'Verification was not approved' : 'Get your verified badge', style: context.text.titleMedium),
                const SizedBox(height: 2),
                Text(rejected ? 'Submit clearer photos to try again.' : 'Verified sellers earn more trust and more messages.', style: context.text.bodySmall),
              ]),
            ),
            AppIcon(AppIcons.chevronRight, color: p.muted),
          ]),
        ),
      ),
    );
  }
}
