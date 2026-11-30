import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/geo_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/new_listings_pill.dart';
import '../../core/utils/formatters.dart';
import '../auth/data/catalog_repository.dart';
import '../auth/data/models.dart';
import '../home/data/listings_repository.dart';
import '../home/presentation/category_counts.dart';
import '../home/presentation/category_rail.dart';
import '../home/presentation/listing_grid.dart';
import '../home/presentation/no_results_suggestions.dart';
import '../home/presentation/top_bar_actions.dart';
import 'filters_sheet.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/realtime/topic_bus.dart';
import '../posting/post_flow.dart';

/// The Browse tab: every active listing, products and services together, with
/// a type switch, category chips with counters, removable filter chips, sorting
/// and the full filter sheet. Cursor paginated through the search_listings function.
class ListingsTab extends StatefulWidget {
  const ListingsTab({super.key});

  @override
  State<ListingsTab> createState() => _ListingsTabState();
}

class _ListingsTabState extends State<ListingsTab> {
  final _repo = locator<ListingsRepository>();
  final _scroll = ScrollController();
  final _text = TextEditingController();
  late final ListingFeedController _feed = ListingFeedController(_load);
  ListingFilters _filters = const ListingFilters();
  LatLng? _here;
  Timer? _debounce;
  bool _showTop = false;
  String? _note;
  late Future<List<Category>> _categories = locator<CatalogRepository>().categories();
  late Future<CategoryCounts> _counts = CategoryCounts.load(_repo, collegeId: _filters.collegeId);
  late Future<TypeCount?> _totals = _loadTotals();
  late final LiveSubscription _live;
  late final LiveSubscription _liveCatalog;

  static const _conditions = {'new': 'New', 'like_new': 'Like new', 'used': 'Used', 'for_parts': 'For parts'};

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final pos = _scroll.position;
      if (pos.pixels >= pos.maxScrollExtent - 600) _feed.loadMore();
      final show = pos.pixels > 700;
      if (show != _showTop) setState(() => _showTop = show);
      _feed.holdUpdates = pos.pixels > 300;
      if (!_feed.holdUpdates && _feed.hasStaged) _feed.applyStaged();
    });
    _feed.refresh();
    // Live: results, counters and favourites follow the server without pulling to refresh.
    _live = liveRefresh({Topic.listings, Topic.favorites}, _onLive, every: const Duration(seconds: 5));
    _liveCatalog = liveRefresh({Topic.catalog}, _onLiveCatalog);
  }

  void _onLive() {
    if (!mounted) return;
    _feed.refreshSilently();
    setState(_reloadCounts);
  }

  void _onLiveCatalog() {
    if (!mounted) return;
    setState(() {
      _categories = locator<CatalogRepository>().categories(refresh: true);
      _reloadCounts();
    });
  }

  @override
  void dispose() {
    _live.cancel();
    _liveCatalog.cancel();
    _debounce?.cancel();
    _scroll.dispose();
    _text.dispose();
    _feed.dispose();
    super.dispose();
  }

  Future<List<Listing>> _load(Listing? after) =>
      _repo.search(_filters, after: after, lat: _here?.latitude, lng: _here?.longitude);

  Future<TypeCount?> _loadTotals() async {
    try {
      return await _repo.typeTotals(collegeId: _filters.collegeId, categoryId: _filters.categoryId);
    } catch (_) {
      return null; // the counters are optional
    }
  }

  void _reloadCounts() {
    _counts = CategoryCounts.load(_repo, collegeId: _filters.collegeId);
    _totals = _loadTotals();
  }

  Future<void> _run() async {
    if (_filters.sort == SortOrder.nearest && _here == null) {
      _here = await locator<GeoService>().currentPosition();
      if (_here == null) {
        _filters = _filters.copyWith(sort: SortOrder.newest);
        _note = 'Location is off or not allowed, so results are sorted by newest instead.';
      }
    }
    if (mounted) setState(() {});
    await _feed.refresh();
  }

  Future<void> _apply(ListingFilters next, {bool recount = true}) async {
    setState(() {
      _filters = next;
      _note = null;
      if (recount) _reloadCounts();
    });
    await _run();
  }

  void _onQueryChanged(String v) {
    _debounce?.cancel();
    setState(() {}); // shows or hides the clear button
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      final q = v.trim();
      if (q == _filters.query) return;
      _apply(_filters.copyWith(query: q), recount: false);
    });
  }

  Future<void> _openFilters() async {
    final next = await showFiltersSheet(context, _filters.copyWith(query: _text.text.trim()));
    if (next == null) return;
    await _apply(next);
  }

  void _clearAll() {
    _text.clear();
    _apply(const ListingFilters());
  }

  /// Clears only the extra filters shown as chips; the type, category and search words stay.
  void _clearExtras() => _apply(_filters.copyWith(
        collegeId: null,
        collegeName: null,
        campusId: null,
        campusName: null,
        condition: null,
        minPrice: null,
        maxPrice: null,
        postedWithinDays: null,
        verifiedOnly: false,
        negotiableOnly: false,
        sort: SortOrder.newest,
      ));

  String _priceLabel(ListingFilters f) {
    if (f.minPrice != null && f.maxPrice != null) return '${formatMwk(f.minPrice!)} to ${formatNumber(f.maxPrice!)}';
    if (f.minPrice != null) return 'Over ${formatMwk(f.minPrice!)}';
    return 'Under ${formatMwk(f.maxPrice!)}';
  }

  String _postedLabel(int days) => switch (days) {
        1 => 'Last 24 hours',
        7 => 'Last 7 days',
        30 => 'Last 30 days',
        _ => 'Last $days days',
      };

  List<(String, ListingFilters Function())> _activeChips() {
    final f = _filters;
    return [
      if (f.collegeName != null) (f.collegeName!, () => f.copyWith(collegeId: null, collegeName: null, campusId: null, campusName: null)),
      if (f.campusName != null) (f.campusName!, () => f.copyWith(campusId: null, campusName: null)),
      if (f.condition != null) (_conditions[f.condition] ?? f.condition!, () => f.copyWith(condition: null)),
      if (f.minPrice != null || f.maxPrice != null) (_priceLabel(f), () => f.copyWith(minPrice: null, maxPrice: null)),
      if (f.postedWithinDays != null) (_postedLabel(f.postedWithinDays!), () => f.copyWith(postedWithinDays: null)),
      if (f.verifiedOnly) ('Verified sellers', () => f.copyWith(verifiedOnly: false)),
      if (f.negotiableOnly) ('Negotiable', () => f.copyWith(negotiableOnly: false)),
      if (f.sort != SortOrder.newest) ('Sort: ${f.sort.label}', () => f.copyWith(sort: SortOrder.newest)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final extras = _filters.activeCount - (_filters.type != null ? 1 : 0) - (_filters.categoryId != null ? 1 : 0);
    final chips = _activeChips();
    return AppScaffold(
      appBar: AppBar(
        title: Text('Browse', style: context.text.titleLarge),
        centerTitle: false,
        actions: const [TopBarActions()],
      ),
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
      body: Stack(fit: StackFit.expand, children: [
        RefreshIndicator(
        color: p.primary,
        onRefresh: () async {
          Haptic.tap();
          setState(() {
            _categories = locator<CatalogRepository>().categories(refresh: true);
            _reloadCounts();
          });
          await _feed.refresh();
        },
        child: ListenableBuilder(
          listenable: _feed,
          builder: (context, _) => CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.sm, Space.md),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _text,
                        textInputAction: TextInputAction.search,
                        onChanged: _onQueryChanged,
                        onSubmitted: (v) {
                          _debounce?.cancel();
                          _apply(_filters.copyWith(query: v.trim()), recount: false);
                        },
                        decoration: InputDecoration(
                          hintText: 'Search products and services',
                          prefixIcon: Padding(padding: const EdgeInsets.all(Space.md + 2), child: AppIcon(AppIcons.search, size: 20, color: p.muted)),
                          suffixIcon: _text.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    _text.clear();
                                    _debounce?.cancel();
                                    _apply(_filters.copyWith(query: ''), recount: false);
                                  },
                                  icon: AppIcon(AppIcons.x, size: 20, color: p.muted),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    Stack(clipBehavior: Clip.none, children: [
                      IconButton(
                        tooltip: extras > 0 ? 'Filters, $extras active' : 'Filters',
                        onPressed: _openFilters,
                        icon: AppIcon(AppIcons.filter, color: p.ink),
                      ),
                      if (extras > 0)
                        Positioned(
                          right: 4,
                          top: 4,
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(10)),
                              child: Text(formatCount(extras), style: context.text.labelMedium?.copyWith(color: p.onAccent, fontSize: 11)),
                            ),
                          ),
                        ),
                    ]),
                  ]),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                  child: FutureBuilder<TypeCount?>(
                    future: _totals,
                    builder: (context, snap) => _TypeSwitch(
                      value: _filters.type,
                      totals: snap.data,
                      onChanged: (t) => _apply(_filters.copyWith(type: t, condition: t == 'service' ? null : _filters.condition), recount: false),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: FutureBuilder<List<Category>>(
                  future: _categories,
                  builder: (context, snap) {
                    if (snap.hasError) return const SizedBox(height: Space.md);
                    final cats = snap.data ?? const <Category>[];
                    return FutureBuilder<CategoryCounts>(
                      future: _counts,
                      builder: (context, countSnap) {
                        final counts = countSnap.data;
                        if (counts == null || cats.isEmpty) return const SizedBox(height: 64);
                        return CategoryRail(
                          items: railItems(cats, counts, type: _filters.type, selectedId: _filters.categoryId, allLabel: 'All'),
                          selectedId: _filters.categoryId,
                          onSelected: (it) => _apply(_filters.copyWith(categoryId: it.id, categoryName: it.id == null ? null : it.label)),
                        );
                      },
                    );
                  },
                ),
              ),
              if (chips.isNotEmpty)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                      children: [
                        for (final c in chips)
                          Padding(
                            padding: const EdgeInsets.only(right: Space.sm),
                            child: _ActiveChip(label: c.$1, onRemove: () => _apply(c.$2())),
                          ),
                        TextButton(onPressed: _clearExtras, child: const Text('Clear all')),
                      ],
                    ),
                  ),
                ),
              if (_note != null)
                SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0), child: InlineNotice(_note!, isError: false))),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        _feed.status == FeedStatus.loading || _feed.items.isEmpty
                            ? ' '
                            : '${formatNumber(_feed.items.length)}${_feed.hasMore ? '+' : ''} ${_feed.items.length == 1 && !_feed.hasMore ? 'listing' : 'listings'}',
                        style: context.text.bodySmall,
                      ),
                    ),
                  ]),
                ),
              ),
              ListingSlivers(
                feed: _feed,
                searching: !_filters.isEmpty,
                onClearFilters: _clearAll,
                emptyActionLabel: 'Post a listing',
                onEmptyAction: () => startPosting(context),
                suggestionsFor: NoResultsSuggestions(
                  query: _text.text,
                  onQuery: (t) {
                    _text.text = t;
                    _apply(_filters.copyWith(query: t), recount: false);
                  },
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
            ],
          ),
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
    );
  }
}

/// All, Products and Services in one segmented control, each with its counter.
class _TypeSwitch extends StatelessWidget {
  const _TypeSwitch({required this.value, required this.totals, required this.onChanged});

  final String? value;
  final TypeCount? totals;
  final ValueChanged<String?> onChanged;

  static const _options = <(String?, String)>[(null, 'All'), ('product', 'Products'), ('service', 'Services')];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
      child: Row(children: [
        for (final o in _options)
          Expanded(
            child: Semantics(
              button: true,
              selected: o.$1 == value,
              label: totals == null ? o.$2 : '${o.$2}, ${formatNumber(totals!.forType(o.$1))}',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: Radii.rSm,
                onTap: () {
                  Haptic.toggle();
                  onChanged(o.$1);
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: Space.xs),
                  decoration: BoxDecoration(borderRadius: Radii.rSm, color: o.$1 == value ? p.primary : Colors.transparent),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(o.$2, style: context.text.labelLarge?.copyWith(color: o.$1 == value ? p.onPrimary : p.ink)),
                    if (totals != null) ...[
                      const SizedBox(width: Space.sm),
                      Text(
                        formatCount(totals!.forType(o.$1)),
                        style: context.text.labelLarge?.copyWith(color: o.$1 == value ? p.onPrimary.withOpacity(0.85) : p.muted),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A filter that is on, with an x to switch it off.
class _ActiveChip extends StatelessWidget {
  const _ActiveChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Semantics(
        button: true,
        label: 'Remove filter $label',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: Radii.rSm,
          onTap: () {
            Haptic.tap();
            onRemove();
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.only(left: Space.md, right: Space.sm),
            decoration: BoxDecoration(borderRadius: Radii.rSm, color: p.surfaceAlt, border: Border.all(color: p.border)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: context.text.labelMedium?.copyWith(color: p.ink)),
              const SizedBox(width: Space.xs),
              AppIcon(AppIcons.x, size: 16, color: p.muted),
            ]),
          ),
        ),
      ),
    );
  }
}
