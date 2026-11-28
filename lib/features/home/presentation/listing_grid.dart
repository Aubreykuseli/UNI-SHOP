import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/ui/state_message.dart';
import '../data/listings_repository.dart';
import 'listing_card.dart';

SliverGridDelegate listingGridDelegate(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
  final ratio = 0.68 / (1 + (scale - 1) * 0.7);
  return SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 220,
    mainAxisSpacing: Space.md,
    crossAxisSpacing: Space.md,
    childAspectRatio: ratio.clamp(0.42, 0.8),
  );
}

/// Skeletons, empty, error, grid and a loading row for the next page.
class ListingSlivers extends StatelessWidget {
  const ListingSlivers({
    super.key,
    required this.feed,
    this.searching = false,
    this.onClearFilters,
    this.emptyTitle = 'Nothing posted yet',
    this.emptyMessage = 'New listings from students at your campus will show up here.',
    this.emptyIcon = AppIcons.store,
    this.suggestionsFor,
  });

  final ListingFeedController feed;
  final bool searching;
  final VoidCallback? onClearFilters;
  final String emptyTitle;
  final String emptyMessage;
  final String emptyIcon;

  /// When a search finds nothing, shown under the message so the person has somewhere to go next.
  final Widget? suggestionsFor;

  @override
  Widget build(BuildContext context) {
    switch (feed.status) {
      case FeedStatus.loading:
        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          sliver: SliverGrid(
            gridDelegate: listingGridDelegate(context),
            delegate: SliverChildBuilderDelegate((_, __) => const Skeleton(), childCount: 6),
          ),
        );
      case FeedStatus.error:
        return SliverFillRemaining(
          hasScrollBody: false,
          child: StateMessage(
            icon: AppIcons.wifiOff,
            title: 'Could not load listings',
            message: 'Check your connection and try again.',
            actionLabel: 'Try again',
            onAction: feed.refresh,
          ),
        );
      case FeedStatus.ready:
      case FeedStatus.loadingMore:
        if (feed.items.isEmpty && searching && suggestionsFor != null) {
          return SliverMainAxisGroup(slivers: [
            SliverToBoxAdapter(
              child: StateMessage(
                icon: AppIcons.search,
                title: 'No matches',
                message: 'Try different words or loosen your filters.',
                actionLabel: onClearFilters != null ? 'Clear filters' : null,
                onAction: onClearFilters,
              ),
            ),
            SliverToBoxAdapter(child: suggestionsFor),
          ]);
        }
        if (feed.items.isEmpty) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: StateMessage(
              icon: searching ? AppIcons.search : emptyIcon,
              title: searching ? 'No matches' : emptyTitle,
              message: searching ? 'Try different words or loosen your filters.' : emptyMessage,
              actionLabel: searching && onClearFilters != null ? 'Clear filters' : null,
              onAction: onClearFilters,
            ),
          );
        }
        return SliverMainAxisGroup(
          slivers: [
            if (feed.fromCache)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
                  child: InlineNotice('You are offline. Showing the last listings saved on this phone.', isError: false),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              sliver: SliverGrid(
                gridDelegate: listingGridDelegate(context),
                delegate: SliverChildBuilderDelegate(
                  (_, i) => ListingCard(listing: feed.items[i], onReturn: feed.refresh),
                  childCount: feed.items.length,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.xl),
                child: Center(
                  child: feed.status == FeedStatus.loadingMore
                      ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 2.6))
                      : feed.hasMore
                          ? const SizedBox.shrink()
                          : Text('You have seen everything for now.', style: context.text.bodySmall),
                ),
              ),
            ),
          ],
        );
    }
  }
}
