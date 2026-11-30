import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/ui/state_message.dart';
import '../data/listings_repository.dart';
import 'listing_card.dart';

/// Grid with the same card size everywhere: as many columns as fit (cards up to 220 wide), and each row exactly
/// as tall as a card is for that width and font size. No guessed aspect ratio, so nothing overflows.
SliverGridDelegate listingGridDelegate(BuildContext context) =>
    ListingGridDelegate(scaler: ListingCard.scalerOf(context));

class ListingGridDelegate extends SliverGridDelegate {
  const ListingGridDelegate({required this.scaler, this.maxCrossAxisExtent = 220, this.spacing = Space.md});

  final TextScaler scaler;
  final double maxCrossAxisExtent;
  final double spacing;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final columns = (constraints.crossAxisExtent / (maxCrossAxisExtent + spacing)).ceil().clamp(1, 12);
    final usable = (constraints.crossAxisExtent - spacing * (columns - 1)).clamp(0.0, double.infinity);
    final width = usable / columns;
    final height = ListingCard.heightFor(width, scaler);
    return SliverGridRegularTileLayout(
      crossAxisCount: columns,
      mainAxisStride: height + spacing,
      crossAxisStride: width + spacing,
      childMainAxisExtent: height,
      childCrossAxisExtent: width,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(ListingGridDelegate old) => old.scaler != scaler || old.maxCrossAxisExtent != maxCrossAxisExtent || old.spacing != spacing;
}

/// Skeletons, empty, error, grid and a loading row for the next page.
class ListingSlivers extends StatelessWidget {
  const ListingSlivers({
    super.key,
    required this.feed,
    this.searching = false,
    this.onClearFilters,
    this.emptyTitle = 'No listings yet',
    this.emptyMessage = 'Products and services posted by students will show up here.',
    this.emptyIcon = AppIcons.search,
    this.emptyActionLabel,
    this.onEmptyAction,
    this.suggestionsFor,
  });

  final ListingFeedController feed;
  final bool searching;
  final VoidCallback? onClearFilters;
  final String emptyTitle;
  final String emptyMessage;
  final String emptyIcon;

  /// The button under the "nothing here yet" message (not shown while searching, where "Clear filters" is used).
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;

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
          child: StateMessage.loadFailed(what: 'listings', onRetry: feed.refresh),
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
              actionLabel: searching ? (onClearFilters != null ? 'Clear filters' : null) : (onEmptyAction != null ? emptyActionLabel : null),
              onAction: searching ? onClearFilters : onEmptyAction,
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
