import 'package:flutter/material.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/offline_cache.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/theme/tokens.dart';
import '../home/data/listings_repository.dart';
import '../home/presentation/listing_grid.dart';
import '../../core/ui/app_scaffold.dart';
import '../../core/realtime/topic_bus.dart';
import '../../core/navigation/app_navigator.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  final _repo = locator<ListingsRepository>();
  final _scroll = ScrollController();
  late final ListingFeedController _feed = ListingFeedController(
    (after) => _repo.favorites(after: after),
    cacheKey: locator<OfflineCache>().userKey('favorites'),
    cache: locator<OfflineCache>(),
  );

  late final LiveSubscription _live;

  @override
  void initState() {
    super.initState();
    _feed.refresh();
    _live = liveRefresh({Topic.favorites, Topic.listings}, _feed.refreshSilently);
    _scroll.addListener(() {
      final pos = _scroll.position;
      if (pos.pixels >= pos.maxScrollExtent - 600) _feed.loadMore();
    });
  }

  @override
  void dispose() {
    _live.cancel();
    _scroll.dispose();
    _feed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppScaffold(
      appBar: AppBar(
        title: Text('Saved items', style: context.text.titleLarge),
        leading: IconButton(tooltip: 'Back', onPressed: () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: RefreshIndicator(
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
              const SliverToBoxAdapter(child: SizedBox(height: Space.md)),
              ListingSlivers(feed: _feed, emptyTitle: 'Nothing saved yet', emptyMessage: 'Tap the heart on a listing to keep it here.', emptyIcon: AppIcons.heart, emptyActionLabel: 'Browse listings', onEmptyAction: () => AppNavigator.goToTab(AppNavigator.tabBrowse)),
            ],
          ),
        ),
      ),
    );
  }
}
