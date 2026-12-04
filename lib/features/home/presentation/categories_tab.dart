import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/ui/state_message.dart';
import '../../auth/data/catalog_repository.dart';
import '../../auth/data/models.dart';
import '../data/listings_repository.dart';
import '../../listings/search_screen.dart';
import 'category_counts.dart';
import 'top_bar_actions.dart';
import '../../../core/ui/app_scaffold.dart';
import '../../../core/realtime/topic_bus.dart';

class CategoriesTab extends StatefulWidget {
  const CategoriesTab({super.key});

  @override
  State<CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<CategoriesTab> {
  late Future<List<Category>> _future = locator<CatalogRepository>().categories();
  late Future<CategoryCounts> _counts = CategoryCounts.load(locator<ListingsRepository>());
  late final LiveSubscription _live;
  late final LiveSubscription _liveCatalog;

  @override
  void initState() {
    super.initState();
    _live = liveRefresh({Topic.listings}, () {
      if (mounted) setState(() { _counts = CategoryCounts.load(locator<ListingsRepository>()); });
    });
    _liveCatalog = liveRefresh({Topic.catalog}, () {
      if (mounted) {
        setState(() {
          _future = locator<CatalogRepository>().categories(refresh: true);
          _counts = CategoryCounts.load(locator<ListingsRepository>());
        });
      }
    });
  }

  @override
  void dispose() {
    _live.cancel();
    _liveCatalog.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppScaffold(
      appBar: AppBar(title: Text('Categories', style: context.text.titleLarge), centerTitle: false, actions: const [TopBarActions()]),
      body: FutureBuilder<List<Category>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: Space.md,
                crossAxisSpacing: Space.md,
                childAspectRatio: 2.2,
                children: List.generate(8, (_) => const Skeleton()),
              ),
            );
          }
          if (snap.hasError) {
            return StateMessage.loadFailed(
              what: 'categories',
              onRetry: () => setState(() {
                _future = locator<CatalogRepository>().categories(refresh: true);
                _counts = CategoryCounts.load(locator<ListingsRepository>());
              }),
            );
          }
          final cats = snap.data!;
          // Tile text grows with the font size up to 1.3x, and the tile height follows it exactly.
          final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: kMaxTextScale);
          final tileHeight = (Space.md * 2 + scaler.scale(16) * 1.3 + 2 * scaler.scale(12) * 1.3 + 4).clamp(84.0, 140.0);
          return FutureBuilder<CategoryCounts>(
            future: _counts,
            builder: (context, countSnap) {
              final counts = countSnap.data;
              return RefreshIndicator(
                onRefresh: () async {
                  Haptic.tap();
                  final next = CategoryCounts.load(locator<ListingsRepository>());
                  setState(() { _counts = next; });
                  await next;
                },
                child: GridView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(Space.lg),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 300,
                    mainAxisSpacing: Space.md,
                    crossAxisSpacing: Space.md,
                    mainAxisExtent: tileHeight,
                  ),
                  itemCount: cats.length,
                  itemBuilder: (_, i) {
                    final c = cats[i];
                    final sub = counts == null ? null : typeCountText(counts.byCategory[c.id] ?? const TypeCount());
                    return MediaQuery(
                      data: MediaQuery.of(context).copyWith(textScaler: scaler),
                      child: Semantics(
                      button: true,
                      label: sub == null ? c.name : '${c.name}, $sub',
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: Radii.rMd,
                        onTap: () {
                          Haptic.tap();
                          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SearchScreen(initial: ListingFilters(categoryId: c.id, categoryName: c.name), title: c.name, autofocus: false)));
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
                          child: Row(
                            children: [
                              AppIcon(AppIcons.grid, size: 22, color: p.primary),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                                    if (sub != null) Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: p.muted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ));
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
