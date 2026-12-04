import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show GestureBinding, PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/material.dart';

import '../core/di/service_locator.dart';
import '../core/realtime/topic_bus.dart';
import '../core/theme/tokens.dart';
import '../core/ui/icons.dart';
import '../core/ui/skeleton.dart';
import '../core/ui/verified_badge.dart';
import '../core/utils/formatters.dart';
import '../features/auth/data/catalog_repository.dart';
import '../features/auth/data/models.dart';
import '../features/auth/presentation/registration/user_avatar.dart';
import '../features/home/data/listings_repository.dart';
import '../features/home/data/top_seller.dart';
import '../features/home/presentation/category_counts.dart';
import '../features/home/presentation/home_sections.dart';
import '../features/listings/university_filter.dart';
import '../features/profile/presentation/public_profile_screen.dart';
import '../features/profile/presentation/verification_screen.dart';
import '../features/profile/presentation/verify_card.dart';
import 'web_download_button.dart';
import 'web_layout.dart';
import 'web_pages.dart';

/// Left sidebar: the university filter and the category list with counts.
/// Main pages live in the top bar and account links in the account menu.
/// On tablets it shrinks to a slim rail with icons only.
class WebLeftSidebar extends StatefulWidget {
  const WebLeftSidebar({super.key, required this.collapsed, required this.tab, required this.actions});

  final bool collapsed;
  final ValueListenable<int> tab;
  final WebActions actions;

  @override
  State<WebLeftSidebar> createState() => _WebLeftSidebarState();
}

class _WebLeftSidebarState extends State<WebLeftSidebar> {
  final _repo = locator<ListingsRepository>();
  late Future<List<Category>> _categories = locator<CatalogRepository>().categories();
  late Future<CategoryCounts> _counts = CategoryCounts.load(_repo, collegeId: UniversityFilterState.instance.id);
  late final LiveSubscription _live;
  final _search = TextEditingController();
  final _catScroll = ScrollController();
  String _query = '';
  bool _catOverflow = false;

  @override
  void initState() {
    super.initState();
    UniversityFilterState.instance.addListener(_reload);
    _live = liveRefresh({Topic.listings, Topic.catalog}, _reload, every: const Duration(seconds: 30));
  }

  @override
  void dispose() {
    UniversityFilterState.instance.removeListener(_reload);
    _live.cancel();
    _search.dispose();
    _catScroll.dispose();
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _categories = locator<CatalogRepository>().categories(refresh: true);
      _counts = CategoryCounts.load(_repo, collegeId: UniversityFilterState.instance.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final collapsed = widget.collapsed;
    return SizedBox(
      width: collapsed ? WebBreakpoints.leftRail : WebBreakpoints.leftWide,
      child: ListenableBuilder(
        listenable: Listenable.merge([session, UniversityFilterState.instance]),
        builder: (context, _) {
          final verify = needsVerification(session.profile);
          final uni = UniversityFilterState.instance;
          final top = <Widget>[
            // On the wide layout the get verified card is at the top of the right sidebar. The slim rail
            // (no right sidebar) keeps a Get verified icon here.
            if (verify && collapsed)
              _SideItem(
                icon: AppIcons.shieldCheck,
                label: 'Get verified',
                selected: false,
                collapsed: true,
                onTap: () => widget.actions.open(const VerificationScreen()),
              ),
            Padding(
              padding: EdgeInsets.only(bottom: collapsed ? Space.sm : Space.lg),
              child: UniversityFilterField(
                compact: collapsed,
                collegeId: uni.id,
                collegeName: uni.name,
                onChanged: UniversityFilterState.instance.set,
              ),
            ),
          ];
          final pad = EdgeInsets.symmetric(horizontal: collapsed ? Space.sm : Space.md, vertical: Space.lg);
          if (collapsed) return ListView(padding: pad, children: top);

          // Wide sidebar: the university and verify cards stay at the top, the category list below them
          // scrolls on its own and can be searched.
          return Padding(
            padding: pad,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...top,
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.md, Space.xs, Space.md, Space.sm),
                  child: Text('CATEGORIES', style: context.text.labelMedium?.copyWith(color: p.muted, letterSpacing: AppType.caps)),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                    textInputAction: TextInputAction.search,
                    style: context.text.bodyMedium,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Search categories',
                      prefixIcon: Padding(padding: const EdgeInsets.all(Space.md), child: AppIcon(AppIcons.search, size: 18, color: p.muted)),
                      prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 40),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() {
                                _search.clear();
                                _query = '';
                              }),
                              icon: AppIcon(AppIcons.x, size: 16, color: p.muted),
                            ),
                    ),
                  ),
                ),
                // The list takes all the height down to the bottom of the sidebar. The scroll bar appears only when
                // the categories fill that whole height and there are still more to scroll to.
                Expanded(
                  child: FutureBuilder<List<Category>>(
                    future: _categories,
                    builder: (context, catSnap) {
                      if (catSnap.hasError) return const SizedBox.shrink();
                      final cats = catSnap.data;
                      if (cats == null) {
                        return const Padding(padding: EdgeInsets.all(Space.md), child: Skeleton(height: 120));
                      }
                      return FutureBuilder<CategoryCounts>(
                        future: _counts,
                        builder: (context, countSnap) {
                          final counts = countSnap.data;
                          final known = counts != null && counts.total != null;
                          final byCategory = counts?.byCategory ?? const <String, TypeCount>{};
                          final shown = [
                            for (final c in cats)
                              if ((!known || (byCategory[c.id] ?? const TypeCount()).total > 0) && (_query.isEmpty || c.name.toLowerCase().contains(_query))) c,
                          ];
                          if (shown.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(Space.md),
                              child: Text('No categories match "${_search.text.trim()}".', style: context.text.bodySmall?.copyWith(color: p.muted)),
                            );
                          }
                          // Long category lists scroll inside the sidebar; the university field and search stay put.
                          // The bar is drawn by RawScrollbar with its own colours, so it shows on every browser and theme,
                          // and the mouse wheel is handled here too in case the page behind would otherwise take it.
                          return ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context).copyWith(
                              scrollbars: false,
                              dragDevices: {...ScrollConfiguration.of(context).dragDevices, PointerDeviceKind.mouse},
                            ),
                            child: Listener(
                              onPointerSignal: (e) {
                                if (e is! PointerScrollEvent || !_catScroll.hasClients) return;
                                final pos = _catScroll.position;
                                if (pos.maxScrollExtent <= 0) return;
                                GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
                                  if (ev is! PointerScrollEvent) return;
                                  _catScroll.jumpTo((pos.pixels + ev.scrollDelta.dy).clamp(pos.minScrollExtent, pos.maxScrollExtent));
                                });
                              },
                              child: NotificationListener<ScrollMetricsNotification>(
                                onNotification: (n) {
                                  final over = n.metrics.maxScrollExtent > 0;
                                  if (over != _catOverflow) {
                                    WidgetsBinding.instance.addPostFrameCallback((_) {
                                      if (mounted && over != _catOverflow) setState(() => _catOverflow = over);
                                    });
                                  }
                                  return false;
                                },
                                child: RawScrollbar(
                                controller: _catScroll,
                                thumbVisibility: _catOverflow,
                                trackVisibility: _catOverflow,
                                interactive: true,
                                thickness: 8,
                                radius: const Radius.circular(4),
                                thumbColor: p.muted.withAlpha(150),
                                trackColor: p.surfaceAlt,
                                trackRadius: const Radius.circular(4),
                                minThumbLength: 40,
                                child: ListView(
                                  controller: _catScroll,
                                  primary: false,
                                  physics: const ClampingScrollPhysics(),
                                  padding: const EdgeInsets.only(right: Space.lg),
                                  children: [
                                    for (final c in shown)
                                      _CategoryRow(
                                        name: c.name,
                                        count: known ? (byCategory[c.id] ?? const TypeCount()).total : null,
                                        onTap: () => widget.actions.search(
                                          const ListingFilters().copyWith(categoryId: c.id, categoryName: c.name, collegeId: uni.id, collegeName: uni.name),
                                          title: c.name,
                                          autofocus: false,
                                        ),
                                      ),
                                  ],
                                ),
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// About 8 and a half category rows (one row is about 38 high).

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.collapsed,
    required this.onTap,
    this.badge = 0,
  });

  final String icon;
  final String label;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = selected ? p.link : p.ink;
    final glyph = Badge(
      isLabelVisible: badge > 0,
      label: Text(formatCount(badge)),
      backgroundColor: p.accent,
      textColor: p.onAccent,
      child: AppIcon(icon, size: 22, color: color, strokeWidth: selected ? 2.3 : 1.8),
    );
    final row = Container(
      height: 46,
      padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : Space.md),
      decoration: BoxDecoration(
        borderRadius: Radii.rMd,
        color: selected ? p.surfaceAlt : Colors.transparent,
      ),
      child: collapsed
          ? Center(child: glyph)
          : Row(children: [
              glyph,
              const SizedBox(width: Space.md),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(color: color, fontWeight: selected ? FontWeight.w800 : FontWeight.w700),
                ),
              ),
            ]),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: collapsed ? label : '',
        child: InkWell(borderRadius: Radii.rMd, onTap: onTap, child: row),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.name, required this.count, required this.onTap});

  final String name;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      borderRadius: Radii.rSm,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm + 1),
        child: Row(children: [
          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodyMedium)),
          if (count != null)
            Container(
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.surfaceAlt, shape: count! > 99 ? BoxShape.rectangle : BoxShape.circle, borderRadius: count! > 99 ? BorderRadius.circular(13) : null),
              child: Text(formatCount(count!), style: context.text.labelMedium?.copyWith(color: p.muted, fontWeight: FontWeight.w700, height: 1)),
            ),
        ]),
      ),
    );
  }
}

/// Right sidebar: get verified card (at the very top, for people who still need it), account card, top sellers and the app download card.
class WebRightSidebar extends StatefulWidget {
  const WebRightSidebar({super.key, required this.actions, this.controller, this.selfScroll = false});

  final WebActions actions;

  /// Driven by the page scroll (see the shell). The sidebar has no scroll bar and does not scroll under the
  /// pointer on its own: it moves with the page.
  final ScrollController? controller;

  /// True only where nothing else scrolls (Messages): then the mouse wheel scrolls the sidebar itself.
  final bool selfScroll;

  @override
  State<WebRightSidebar> createState() => _WebRightSidebarState();
}

class _WebRightSidebarState extends State<WebRightSidebar> {
  final _repo = locator<ListingsRepository>();
  late Future<List<TopSeller>> _sellers = _repo.topSellers(limit: 5);
  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    _live = liveRefresh({Topic.listings}, _reload, every: const Duration(seconds: 60));
  }

  @override
  void dispose() {
    _live.cancel();
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() { _sellers = _repo.topSellers(limit: 5); });
  }

  Widget _card(BuildContext context, {required Widget child}) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: Space.lg),
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(color: p.surface, borderRadius: Radii.rLg, border: Border.all(color: p.border)),
      child: child,
    );
  }

  Widget _verify(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (!needsVerification(session.profile)) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: VerifyCta(
            rejected: session.profile?.verification == VerificationStatus.rejected,
            onTap: () => widget.actions.open(const VerificationScreen()),
          ),
        );
      },
    );
  }

  Widget _account(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        // Guests already have Sign in and Create account in the top bar, sellers have Post listing
        // there and Seller dashboard in the left sidebar, so no card repeats them here.
        if (!session.signedIn) return const SizedBox.shrink();
        if (!(session.profile?.isSeller ?? false)) {
          return const Padding(padding: EdgeInsets.only(bottom: Space.lg), child: StartSellingCard());
        }
        return const SizedBox.shrink();
      },
    );
  }

  Widget _topSellers(BuildContext context) {
    final t = context.text;
    final p = context.palette;
    return FutureBuilder<List<TopSeller>>(
      future: _sellers,
      builder: (context, snap) {
        if (snap.hasError) return const SizedBox.shrink();
        final items = snap.data;
        if (items != null && items.isEmpty) return const SizedBox.shrink();
        return _card(
          context,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text('Top sellers', style: t.titleLarge)),
                TextButton(onPressed: () => widget.actions.select(4), child: const Text('See all')),
              ]),
              const SizedBox(height: Space.xs),
              if (items == null)
                const Skeleton(height: 120)
              else
                for (final s in items)
                  InkWell(
                    borderRadius: Radii.rMd,
                    onTap: () => widget.actions.open(PublicProfileScreen(userId: s.id)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.sm),
                      child: Row(children: [
                        UserAvatar(name: s.name, path: s.avatarPath, size: 40),
                        const SizedBox(width: Space.md),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Flexible(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall)),
                              const SizedBox(width: Space.xs),
                              VerifiedBadge(verified: s.verified, compact: true),
                            ]),
                            Text(
                              s.hasRating
                                  ? '${s.ratingAvg.toStringAsFixed(1)} rating, ${countLabel(s.listingCount, 'listing')}'
                                  : countLabel(s.listingCount, 'listing'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodySmall?.copyWith(color: p.muted),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }

  Widget _getApp(BuildContext context) {
    final t = context.text;
    final p = context.palette;
    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Get the Android app', style: t.titleLarge),
          const SizedBox(height: Space.xs),
          Text('Faster browsing, chat alerts and posting from your phone.', style: t.bodyMedium?.copyWith(color: p.muted)),
          const SizedBox(height: Space.md),
          const AndroidDownloadButton(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: WebBreakpoints.right,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: ListView(
          controller: widget.controller,
          primary: false,
          physics: widget.selfScroll ? const ClampingScrollPhysics() : const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(Space.lg),
          children: [_verify(context), _account(context), _topSellers(context), _getApp(context)],
        ),
      ),
    );
  }
}
