import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/services/offline_cache.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/ui/skeleton.dart';
import '../../auth/data/catalog_repository.dart';
import '../../auth/data/models.dart';
import '../../listings/search_screen.dart';
import '../../listings/university_filter.dart';
import 'top_bar_actions.dart';
import '../../profile/presentation/verification_screen.dart';
import '../data/listings_repository.dart';
import 'listing_card.dart';
import 'listing_grid.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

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
  late Future<List<Listing>> _newest = _repo.search(const ListingFilters(), limit: 10);
  late Future<List<Listing>> _trending = _repo.search(const ListingFilters(sort: SortOrder.popular), limit: 10);
  Future<List<Listing>>? _campus;

  @override
  void initState() {
    super.initState();
    _feed.refresh();
    _scroll.addListener(() {
      final pos = _scroll.position;
      if (pos.pixels >= pos.maxScrollExtent - 600) _feed.loadMore();
      final show = pos.pixels > 700;
      if (show != _showTop) setState(() => _showTop = show);
    });
    session.addListener(_onSession);
    _loadCampus();
  }

  @override
  void dispose() {
    session.removeListener(_onSession);
    _scroll.dispose();
    _feed.dispose();
    super.dispose();
  }

  void _onSession() {
    _loadCampus();
    if (mounted) setState(() {});
  }

  void _loadCampus() {
    final cid = session.profile?.collegeId;
    _campus = cid == null ? null : _repo.search(ListingFilters(collegeId: cid), limit: 10);
  }

  Future<void> _refreshAll() async {
    Haptic.tap();
    setState(() {
      _categories = locator<CatalogRepository>().categories(refresh: true);
      _newest = _repo.search(const ListingFilters(), limit: 10);
      _trending = _repo.search(const ListingFilters(sort: SortOrder.popular), limit: 10);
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
        child: RefreshIndicator(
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
                      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.xs, Space.sm),
                      child: Row(children: [
                        const BrandMark(height: 36),
                        const Spacer(),
                        const TopBarActions(),
                      ]),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                      child: Semantics(
                        button: true,
                        label: 'Search products and services',
                        excludeSemantics: true,
                        child: InkWell(
                          borderRadius: Radii.rMd,
                          onTap: _openSearch,
                          child: Container(
                            height: 52,
                            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                            decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
                            child: Row(children: [
                              AppIcon(AppIcons.search, size: 20, color: p.muted),
                              const SizedBox(width: Space.md),
                              Expanded(child: Text('Search products and services', style: context.text.bodyLarge?.copyWith(color: p.muted))),
                              AppIcon(AppIcons.filter, size: 20, color: p.muted),
                            ]),
                          ),
                        ),
                      ),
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
                          _feed.refresh();
                        },
                      ),
                    ),
                  ),
                  if (needsVerification)
                    SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0), child: _VerifyCta(rejected: profile.verification == VerificationStatus.rejected))),
                  SliverToBoxAdapter(
                    child: FutureBuilder<List<Category>>(
                      future: _categories,
                      builder: (context, snap) {
                        // If categories cannot load, the row simply stays hidden. Pull down to try again.
                        if (snap.hasError) return const SizedBox(height: Space.sm);
                        final cats = snap.data ?? const <Category>[];
                        return SizedBox(
                          height: 64,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
                            itemCount: cats.length + 1,
                            separatorBuilder: (_, __) => const SizedBox(width: Space.sm),
                            itemBuilder: (_, i) {
                              final cat = i == 0 ? null : cats[i - 1];
                              return _FilterChip(
                                label: cat?.name ?? 'All',
                                selected: _filters.categoryId == cat?.id,
                                onTap: () {
                                  _filters = _filters.copyWith(categoryId: cat?.id, categoryName: cat?.name);
                                  _feed.refresh();
                                },
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
                  if (allCategories) ...[
                    _Section(title: 'New arrivals', future: _newest, onSeeAll: () => _openSearch(const ListingFilters(), 'New arrivals')),
                    _Section(title: 'Trending', future: _trending, onSeeAll: () => _openSearch(const ListingFilters(sort: SortOrder.popular))),
                    if (_campus != null && profile != null && profile.collegeName != null)
                      _Section(
                        title: 'Recommended for ${profile.collegeName!.split(' ').length > 3 ? 'your campus' : profile.collegeName!}',
                        future: _campus!,
                        onSeeAll: () => _openSearch(ListingFilters(collegeId: profile.collegeId, collegeName: profile.collegeName)),
                      ),
                    SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.md), child: Text('Latest listings', style: context.text.titleLarge))),
                  ],
                  ListingSlivers(
                    feed: _feed,
                    searching: !allCategories,
                    onClearFilters: () {
                      _filters = const ListingFilters();
                      _feed.refresh();
                    },
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.future, required this.onSeeAll});
  final String title;
  final Future<List<Listing>> future;
  final VoidCallback onSeeAll;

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
                  Expanded(child: Text(title, style: context.text.titleLarge)),
                  TextButton(onPressed: onSeeAll, child: const Text('See all')),
                ]),
              ),
              SizedBox(
                height: 258,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
                  itemCount: items?.length ?? 4,
                  separatorBuilder: (_, __) => const SizedBox(width: Space.md),
                  itemBuilder: (_, i) => SizedBox(width: 160, child: items == null ? const Skeleton() : ListingCard(listing: items[i])),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rSm,
        onTap: () {
          Haptic.tap();
          onTap();
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          decoration: BoxDecoration(borderRadius: Radii.rSm, color: selected ? p.primary : Colors.transparent, border: Border.all(color: selected ? p.primary : p.border)),
          child: Text(label, style: context.text.labelMedium?.copyWith(color: selected ? p.onPrimary : p.ink)),
        ),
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
