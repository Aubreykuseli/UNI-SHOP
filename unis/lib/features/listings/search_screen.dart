import '../../core/ui/network_banner.dart';
import 'dart:async';

import '../../core/utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/geo_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../home/data/listings_repository.dart';
import '../home/presentation/listing_grid.dart';
import '../home/presentation/no_results_suggestions.dart';
import 'filters_sheet.dart';
import 'university_filter.dart';
import '../../core/ui/app_scaffold.dart';
import '../../web/web_layout.dart';
import '../../core/realtime/topic_bus.dart';

/// Debounced search with suggestions, recent searches and the full filter set.
/// Results are cursor paginated through the search_listings database function.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initial = const ListingFilters(), this.title, this.autofocus = true});

  final ListingFilters initial;
  final String? title;
  final bool autofocus;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const _recentKey = 'recent_searches';
  final _repo = locator<ListingsRepository>();
  final _prefs = locator<SharedPreferences>();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  late final TextEditingController _text = TextEditingController(text: widget.initial.query);
  late ListingFilters _filters = widget.initial;
  late final ListingFeedController _feed = ListingFeedController(_load);
  late final LiveSubscription _live;
  LatLng? _here;
  Timer? _debounce;
  List<String> _suggestions = const [];
  List<String> _recent = const [];
  bool _typing = false;
  bool _showTop = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    _recent = _prefs.getStringList(_recentKey) ?? const [];
    _focus.addListener(() => setState(() {}));
    _scroll.addListener(() {
      final pos = _scroll.position;
      if (pos.pixels >= pos.maxScrollExtent - 600) _feed.loadMore();
      final show = pos.pixels > 700;
      if (show != _showTop) setState(() => _showTop = show);
    });
    _prepareAndRun();
    _live = liveRefresh({Topic.listings, Topic.favorites}, _feed.refreshSilently);
  }

  @override
  void dispose() {
    _live.cancel();
    _debounce?.cancel();
    _scroll.dispose();
    _focus.dispose();
    _text.dispose();
    _feed.dispose();
    super.dispose();
  }

  Future<List<Listing>> _load(Listing? after) =>
      _repo.search(_filters, after: after, lat: _here?.latitude, lng: _here?.longitude);

  Future<void> _prepareAndRun() async {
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

  void _onChanged(String v) {
    _debounce?.cancel();
    setState(() => _typing = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      if (v.trim().length >= 2) {
        try {
          final s = await _repo.suggestions(v.trim());
          if (mounted && _text.text == v) setState(() => _suggestions = s);
        } catch (_) {/* suggestions are optional */}
      } else {
        setState(() => _suggestions = const []);
      }
    });
  }

  Future<void> _submit(String v) async {
    _debounce?.cancel();
    _focus.unfocus();
    final q = v.trim();
    setState(() {
      _typing = false;
      _suggestions = const [];
      _filters = _filters.copyWith(query: q);
      _note = null;
    });
    if (q.isNotEmpty) {
      final list = [q, ..._recent.where((r) => r.toLowerCase() != q.toLowerCase())].take(8).toList();
      _recent = list;
      await _prefs.setStringList(_recentKey, list);
    }
    await _prepareAndRun();
  }

  Future<void> _openFilters() async {
    final next = await showFiltersSheet(context, _filters.copyWith(query: _text.text.trim()));
    if (next == null) return;
    setState(() {
      _filters = next;
      _note = null;
    });
    await _prepareAndRun();
  }

  void _clearAll() {
    _text.clear();
    setState(() {
      _filters = const ListingFilters();
      _note = null;
    });
    _prepareAndRun();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final showDropdown = _focus.hasFocus && _typing;
    final count = _filters.activeCount;
    // On the website the search box only shows when search was opened from the search icon in the top bar, and
    // the university picker lives in Filters. Category results show just the results and the filter button.
    final web = WebEmbed.embedded(context);
    final showSearch = !web || widget.autofocus;
    return AppScaffold(
      showBanner: false,
      floatingActionButton: _showTop
          ? FloatingActionButton.small(
              tooltip: 'Back to top',
              elevation: 0,
              backgroundColor: p.accent,
              foregroundColor: p.onAccent,
              shape: RoundedRectangleBorder(borderRadius: Radii.rMd),
              onPressed: () => _scroll.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic),
              child: AppIcon(AppIcons.arrowUp, color: p.onAccent),
            )
          : null,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.sm, Space.sm),
            child: Row(children: [
              if (!web || Navigator.of(context).canPop()) IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
              if (!showSearch) Expanded(child: Padding(padding: const EdgeInsets.only(left: Space.md), child: Text(widget.title ?? 'Results', style: context.text.titleLarge))),
              if (showSearch)
              Expanded(
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  autofocus: widget.autofocus && widget.initial.query.isEmpty,
                  textInputAction: TextInputAction.search,
                  onChanged: _onChanged,
                  onSubmitted: _submit,
                  decoration: InputDecoration(
                    hintText: widget.title ?? 'Search products and services',
                    prefixIcon: Padding(padding: const EdgeInsets.all(Space.md + 2), child: AppIcon(AppIcons.search, size: 20, color: p.muted)),
                    suffixIcon: _text.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _text.clear();
                              _submit('');
                            },
                            icon: AppIcon(AppIcons.x, size: 20, color: p.muted),
                          ),
                  ),
                ),
              ),
              Stack(clipBehavior: Clip.none, children: [
                IconButton(tooltip: 'Filters', onPressed: _openFilters, icon: AppIcon(AppIcons.filter, color: p.ink)),
                if (count > 0)
                  Positioned(
                    right: 4,
                    top: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(10)),
                      child: Text(formatCount(count), style: context.text.labelSmall?.copyWith(color: p.onAccent)),
                    ),
                  ),
              ]),
            ]),
          ),
          const NetworkBanner(),
          if (!web)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            child: UniversityFilterField(
              collegeId: _filters.collegeId,
              collegeName: _filters.collegeName,
              onChanged: (c) {
                setState(() {
                  _filters = _filters.copyWith(query: _text.text.trim(), collegeId: c?.id, collegeName: c?.name, campusId: null, campusName: null);
                  _note = null;
                });
                _prepareAndRun();
              },
            ),
          ),
          if (_note != null) Padding(padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm), child: InlineNotice(_note!, isError: false)),
          Expanded(
            child: showDropdown
                ? _Suggestions(
                    typed: _text.text.trim(),
                    suggestions: _suggestions,
                    recent: _recent,
                    onPick: (s) {
                      _text.text = s;
                      _submit(s);
                    },
                    onClearRecent: () async {
                      await _prefs.remove(_recentKey);
                      setState(() { _recent = const []; });
                    },
                  )
                : RefreshIndicator(
                    onRefresh: () async {
                      Haptic.tap();
                      await _feed.refresh();
                    },
                    child: ListenableBuilder(
                      listenable: _feed,
                      builder: (context, _) => CustomScrollView(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          if (_feed.status == FeedStatus.ready && _feed.items.isNotEmpty)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
                                child: Text(
                                  '${formatNumber(_feed.items.length)}${_feed.hasMore ? '+' : ''} results${_filters.query.isEmpty ? '' : ' for "${_filters.query}"'}',
                                  style: context.text.bodySmall,
                                ),
                              ),
                            ),
                          ListingSlivers(
                            feed: _feed,
                            searching: !_filters.isEmpty,
                            onClearFilters: _clearAll,
                            suggestionsFor: NoResultsSuggestions(
                              query: _filters.query,
                              onQuery: (t) {
                                _text.text = t;
                                _submit(t);
                              },
                            ),
                          ),
                          const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
                        ],
                      ),
                    ),
                  ),
          ),
        ]),
      ),
    );
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.typed, required this.suggestions, required this.recent, required this.onPick, required this.onClearRecent});

  final String typed;
  final List<String> suggestions;
  final List<String> recent;
  final ValueChanged<String> onPick;
  final VoidCallback onClearRecent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final showRecent = typed.isEmpty;
    final items = showRecent ? recent : suggestions;
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Text(showRecent ? 'Your recent searches will show here.' : 'Press search to look for "$typed".', style: context.text.bodyMedium?.copyWith(color: p.muted)),
      );
    }
    return ListView(children: [
      if (showRecent)
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.sm, 0),
          child: Row(children: [Expanded(child: Text('Recent searches', style: context.text.titleMedium)), TextButton(onPressed: onClearRecent, child: const Text('Clear'))]),
        ),
      for (final s in items)
        ListTile(
          leading: AppIcon(showRecent ? AppIcons.clock : AppIcons.search, size: 20, color: p.muted),
          title: Text(s, style: context.text.bodyLarge),
          onTap: () {
            Haptic.tap();
            onPick(s);
          },
        ),
    ]);
  }
}
