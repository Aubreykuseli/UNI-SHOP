import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/utils/formatters.dart';
import '../../listings/listing_detail_screen.dart';
import '../data/listings_repository.dart';

class ListingCard extends StatelessWidget {
  const ListingCard({super.key, required this.listing, this.onReturn});

  final Listing listing;

  /// Called when the person comes back from the detail page (favorites may have changed).
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final repo = locator<ListingsRepository>();
    final price = listing.price == null ? 'Price on request' : formatMwk(listing.price!);
    final thumb = listing.thumbPaths.isNotEmpty ? listing.thumbPaths.first : (listing.imagePaths.isNotEmpty ? listing.imagePaths.first : null);
    final hidden = listing.status != null && listing.status != 'active';
    return Semantics(
      button: true,
      label: '${listing.title}, $price${listing.negotiable ? ', negotiable' : ''}${listing.sellerVerified ? ', verified seller' : ''}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ListingDetailScreen(listingId: listing.id)));
          onReturn?.call();
        },
        child: Container(
          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border), color: p.surface),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(fit: StackFit.expand, children: [
                  thumb == null
                      ? Container(color: p.surfaceAlt, alignment: Alignment.center, child: AppIcon(AppIcons.image, size: 32, color: p.muted))
                      : CachedNetworkImage(
                          imageUrl: repo.imageUrl(thumb),
                          fit: BoxFit.cover,
                          fadeInDuration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
                          placeholder: (_, __) => const Skeleton(radius: 0),
                          errorWidget: (_, __, ___) => Container(color: p.surfaceAlt, alignment: Alignment.center, child: AppIcon(AppIcons.image, size: 32, color: p.muted)),
                        ),
                  if (hidden)
                    Positioned(
                      left: Space.sm,
                      top: Space.sm,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
                        decoration: BoxDecoration(color: p.ink, borderRadius: Radii.rSm),
                        child: Text(listing.status == 'sold' ? 'Sold' : listing.status == 'archived' ? 'Archived' : 'Hidden', style: context.text.labelMedium?.copyWith(color: p.bg, fontSize: 12)),
                      ),
                    ),
                  if (listing.isFavorite)
                    Positioned(right: Space.sm, top: Space.sm, child: AppIcon(AppIcons.heart, size: 22, color: Brand.orange, filled: true)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(listing.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleMedium?.copyWith(fontSize: 14.5)),
                    const SizedBox(height: Space.xs),
                    Text(price, style: context.text.labelLarge?.copyWith(color: p.link)),
                    const SizedBox(height: 2),
                    Row(children: [
                      if (listing.sellerVerified) ...[const AppIconVerified(), const SizedBox(width: 4)],
                      Expanded(
                        child: Text(
                          [if (listing.negotiable) 'Negotiable', if (listing.distanceKm != null) formatDistance(listing.distanceKm! * 1000)].join('  '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall,
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppIconVerified extends StatelessWidget {
  const AppIconVerified({super.key});

  @override
  Widget build(BuildContext context) =>
      Semantics(label: 'Verified seller', child: AppIcon(AppIcons.shieldCheck, size: 15, color: context.palette.success));
}
