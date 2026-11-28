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

class CategoriesTab extends StatefulWidget {
  const CategoriesTab({super.key});

  @override
  State<CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<CategoriesTab> {
  late Future<List<Category>> _future = locator<CatalogRepository>().categories();
  late Future<CategoryCounts> _counts = CategoryCounts.load(locator<ListingsRepository>());

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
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
            return StateMessage(
              icon: AppIcons.wifiOff,
              title: 'Could not load categories',
              message: 'Check your connection and try again.',
              actionLabel: 'Try again',
              onAction: () => setState(() {
                _future = locator<CatalogRepository>().categories(refresh: true);
                _counts = CategoryCounts.load(locator<ListingsRepository>());
              }),
            );
          }
          final cats = snap.data!;
          return FutureBuilder<CategoryCounts>(
            future: _counts,
            builder: (context, countSnap) {
              final counts = countSnap.data;
              return RefreshIndicator(
                onRefresh: () async {
                  Haptic.tap();
                  final next = CategoryCounts.load(locator<ListingsRepository>());
                  setState(() => _counts = next);
                  await next;
                },
                child: GridView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(Space.lg),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 300,
                    mainAxisSpacing: Space.md,
                    crossAxisSpacing: Space.md,
                    mainAxisExtent: 84,
                  ),
                  itemCount: cats.length,
                  itemBuilder: (_, i) {
                    final c = cats[i];
                    final sub = counts == null ? null : typeCountText(counts.byCategory[c.id] ?? const TypeCount());
                    return Semantics(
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
                    );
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
