import 'dart:async';

import '../../../web/web_layout.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/app_scaffold.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/ui/state_message.dart';
import '../../../core/ui/verified_badge.dart';
import '../../../core/utils/errors.dart';
import '../../auth/presentation/registration/user_avatar.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../data/listings_repository.dart';
import '../data/top_seller.dart';
import 'top_bar_actions.dart';
import '../../../core/realtime/topic_bus.dart';
import '../../posting/post_flow.dart';
import '../../../core/ui/app_spinner.dart';

/// The Sellers tab: everyone selling on UNI-SHOP, searchable and sortable. Open to guests.
class SellersScreen extends StatefulWidget {
  const SellersScreen({super.key});

  @override
  State<SellersScreen> createState() => _SellersScreenState();
}

class _SellersScreenState extends State<SellersScreen> {
  static const _pageSize = 20;
  static const _sorts = [('top', 'Top'), ('rating', 'Best rated'), ('new', 'Newest')];

  final _repo = locator<ListingsRepository>();
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;

  final List<TopSeller> _items = [];
  String _sort = 'top';
  String _query = '';
  bool _loading = true;
  bool _error = false;
  bool _more = true;
  bool _loadingMore = false;
  int _fetched = 0; // rows the server returned, including yourself, so paging offsets stay right
  int _gen = 0; // drops answers that arrive after a newer search

  String? get _myId => locator<SupabaseClient>().auth.currentUser?.id;
  List<TopSeller> _withoutMe(List<TopSeller> page) {
    final me = _myId;
    return me == null ? page : page.where((s) => s.id != me).toList();
  }

  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    // Seller ranking and listing counts change as people post; skip while a long list is open so it does not jump.
    _live = liveRefresh({Topic.listings}, () async {
      if (mounted && _items.length <= _pageSize) await _load(silent: true);
    });
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 500) _loadMore();
    });
    _load();
  }

  @override
  void dispose() {
    _live.cancel();
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    final gen = ++_gen;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    try {
      final page = await _repo.sellers(query: _query.isEmpty ? null : _query, sort: _sort, limit: _pageSize);
      if (!mounted || gen != _gen) return;
      setState(() {
        _fetched = page.length;
        _items
          ..clear()
          ..addAll(_withoutMe(page));
        _more = page.length >= _pageSize;
        _loading = false;
        _error = false;
      });
    } catch (e, st) {
      reportError(e, st, where: 'sellers_load');
      if (!mounted || gen != _gen) return;
      setState(() {
        _loading = false;
        _error = _items.isEmpty;
      });
      if (_items.isNotEmpty) showAppSnack(context, friendlyMessage(e), isError: true);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_more || _items.isEmpty) return;
    final gen = _gen;
    setState(() => _loadingMore = true);
    try {
      final page = await _repo.sellers(query: _query.isEmpty ? null : _query, sort: _sort, offset: _fetched, limit: _pageSize);
      if (!mounted || gen != _gen) return;
      setState(() {
        _fetched += page.length;
        final seen = _items.map((s) => s.id).toSet();
        _items.addAll(_withoutMe(page).where((s) => !seen.contains(s.id)));
        _more = page.length >= _pageSize;
      });
    } catch (e, st) {
      reportError(e, st, where: 'sellers_more');
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onQuery(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final q = v.trim();
      if (q == _query) return;
      _query = q;
      _load();
    });
  }

  void _setSort(String s) {
    if (s == _sort) return;
    Haptic.toggle();
    _sort = s;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppScaffold(
      appBar: AppBar(title: Text('Sellers', style: context.text.titleLarge), centerTitle: false, actions: WebEmbed.embedded(context) ? null : const [TopBarActions()]),
      body: SafeArea(
        child: ContentWidth(
          maxWidth: 720,
          padding: EdgeInsets.zero,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.sm),
              child: TextField(
                controller: _search,
                onChanged: _onQuery,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search sellers by name or username',
                  prefixIcon: Padding(padding: const EdgeInsets.symmetric(horizontal: Space.md + 2), child: AppIcon(AppIcons.search, size: 20, color: p.muted)),
                  prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: AppIcon(AppIcons.x, size: 20, color: p.muted),
                          onPressed: () {
                            _search.clear();
                            _query = '';
                            setState(() {});
                            _load();
                          },
                        ),
                ),
              ),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                children: [
                  for (final o in _sorts)
                    Padding(
                      padding: const EdgeInsets.only(right: Space.sm),
                      child: ChoiceChip(
                        label: Text(o.$2),
                        selected: _sort == o.$1,
                        showCheckmark: false,
                        onSelected: (_) => _setSort(o.$1),
                        selectedColor: p.primary,
                        labelStyle: context.text.labelMedium?.copyWith(color: _sort == o.$1 ? p.onPrimary : p.ink),
                        side: BorderSide(color: _sort == o.$1 ? p.primary : p.border),
                        shape: RoundedRectangleBorder(borderRadius: Radii.rSm),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.xs),
            Expanded(child: _body(p)),
          ]),
        ),
      ),
    );
  }

  Widget _body(AppPalette p) {
    if (_loading) {
      return ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(Space.lg),
        itemCount: 7,
        separatorBuilder: (_, __) => const SizedBox(height: Space.md),
        itemBuilder: (_, __) => const Skeleton(height: 76),
      );
    }
    if (_error) return ScrollableCenter(child: StateMessage.loadFailed(what: 'sellers', onRetry: _load));
    return RefreshIndicator(
      onRefresh: () async {
        Haptic.tap();
        await _load(silent: true);
      },
      child: _items.isEmpty
          ? ScrollableCenter(
              child: StateMessage(
                icon: AppIcons.users,
                title: _query.isEmpty ? 'No sellers yet' : 'No sellers found',
                message: _query.isEmpty ? 'Sellers show up here as soon as they set up their shop.' : 'Check the spelling or try a different name.',
                actionLabel: _query.isEmpty ? (canPostListings ? 'Post a listing' : 'Become a seller') : 'Clear search',
                onAction: _query.isEmpty
                    ? () => startPosting(context)
                    : () {
                        _search.clear();
                        _query = '';
                        setState(() {});
                        _load();
                      },
              ),
            )
          : ListView.separated(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.xxl),
              itemCount: _items.length + (_loadingMore ? 1 : 0),
              separatorBuilder: (_, __) => const SizedBox(height: Space.md),
              itemBuilder: (context, i) {
                if (i >= _items.length) return const Padding(padding: EdgeInsets.all(Space.lg), child: Center(child: AppSpinner()));
                return _SellerRow(seller: _items[i]);
              },
            ),
    );
  }
}

class _SellerRow extends StatelessWidget {
  const _SellerRow({required this.seller});
  final TopSeller seller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final listings = '${seller.listingCount} ${seller.listingCount == 1 ? 'listing' : 'listings'}';
    final rating = seller.hasRating ? '${seller.ratingAvg.toStringAsFixed(1)} (${seller.ratingCount})' : 'New seller';
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: [
        seller.name,
        seller.verified ? 'verified' : 'not verified',
        seller.hasRating ? 'rated ${seller.ratingAvg.toStringAsFixed(1)} from ${seller.ratingCount} reviews' : 'no reviews yet',
        listings,
        if (seller.college != null) seller.college!,
      ].join(', '),
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: () {
          Haptic.tap();
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PublicProfileScreen(userId: seller.id)));
        },
        child: Container(
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border), color: p.surface),
          child: Row(children: [
            UserAvatar(name: seller.name, path: seller.avatarPath, size: 56),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(seller.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                const SizedBox(height: 2),
                Row(children: [
                  VerifiedBadge(verified: seller.verified, compact: true),
                  const SizedBox(width: Space.sm),
                  AppIcon(AppIcons.star, size: 14, color: seller.hasRating ? Brand.orange : p.muted, filled: seller.hasRating),
                  const SizedBox(width: 3),
                  Flexible(child: Text(rating, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall)),
                ]),
                const SizedBox(height: 2),
                Text(
                  seller.college == null ? listings : '$listings  ·  ${seller.college}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(color: p.muted),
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
