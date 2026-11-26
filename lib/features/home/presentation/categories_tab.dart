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
import 'top_bar_actions.dart';

class CategoriesTab extends StatefulWidget {
  const CategoriesTab({super.key});

  @override
  State<CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<CategoriesTab> {
  late Future<List<Category>> _future = locator<CatalogRepository>().categories();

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
              }),
            );
          }
          final cats = snap.data!;
          return GridView.builder(
            padding: const EdgeInsets.all(Space.lg),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 260,
              mainAxisSpacing: Space.md,
              crossAxisSpacing: Space.md,
              mainAxisExtent: 76,
            ),
            itemCount: cats.length,
            itemBuilder: (_, i) {
              final c = cats[i];
              return Semantics(
                button: true,
                label: c.name,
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
                        Expanded(child: Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleMedium)),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

