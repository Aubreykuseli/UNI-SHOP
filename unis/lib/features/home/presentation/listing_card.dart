import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/rail_arrows.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/presentation/registration/user_avatar.dart';
import '../../listings/listing_detail_screen.dart';
import '../data/listings_repository.dart';
import '../../../core/ui/listing_placeholder.dart';
import '../../../core/ui/net_image.dart';

/// Product and service card. Every card has the same height for a given width: a square photo plus a
/// text area of exact size (title always reserves two lines, price one, details one), so grids and rails
/// line up, long titles end with "...", and nothing can overflow. [heightFor] is the single source of
/// that height and is used by the grid and by every horizontal row of cards.
class ListingCard extends StatelessWidget {
  const ListingCard({super.key, required this.listing, this.onReturn});

  final Listing listing;

  /// Called when the person comes back from the detail page (favorites may have changed).
  final VoidCallback? onReturn;

  /// Text in a card grows with the phone's font size, but only up to this much, so cards stay compact.
  static const maxTextScale = kMaxTextScale;

  static const _titleSize = AppType.titleS;
  static const _titleLine = 1.25;
  static const _priceSize = AppType.titleS;
  static const _metaSize = AppType.caption;
  static const _textLine = 1.3;
  static const _gapTitlePrice = 4.0;
  static const _gapPriceMeta = 2.0;
  static const _border = 1.0;
  static const _avatarSize = 18.0;

  static TextScaler clampScaler(TextScaler s) => s.clamp(maxScaleFactor: maxTextScale);

  static TextScaler scalerOf(BuildContext context) => clampScaler(MediaQuery.textScalerOf(context));

  static double _titleBox(TextScaler s) => 2 * s.scale(_titleSize) * _titleLine;
  static double _priceBox(TextScaler s) => s.scale(_priceSize) * _textLine;
  static double _metaBox(TextScaler s) => math.max(s.scale(_metaSize) * _textLine, _avatarSize);

  /// Height of the text area under the photo.
  static double infoHeight(TextScaler s) =>
      Space.md * 2 + _titleBox(s) + _gapTitlePrice + _priceBox(s) + _gapPriceMeta + _metaBox(s) + 1;

  /// Total card height for a card [width] wide (square photo, then the text area).
  static double heightFor(double width, TextScaler s) => width + infoHeight(s);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scaler = scalerOf(context);
    final repo = locator<ListingsRepository>();
    final price = listing.price == null ? 'Price on request' : formatMwk(listing.price!);
    final thumb = listing.thumbPaths.isNotEmpty ? listing.thumbPaths.first : (listing.imagePaths.isNotEmpty ? listing.imagePaths.first : null);
    final hidden = listing.status != null && listing.status != 'active';
    final distance = listing.distanceKm == null ? null : formatDistance(listing.distanceKm! * 1000);
    final seller = listing.sellerName;

    TextStyle? style(TextStyle? base, double size, FontWeight? weight, Color? color) =>
        base?.copyWith(fontSize: size, height: _textLine, fontWeight: weight, color: color);
    StrutStyle strut(double size, double line) => StrutStyle(fontSize: size, height: line, forceStrutHeight: true);

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: Semantics(
        button: true,
        label: '${listing.title}, $price${seller != null ? ', sold by $seller' : ''}${listing.sellerVerified ? ', verified seller' : ''}',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: Radii.rMd,
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ListingDetailScreen(listingId: listing.id)));
            onReturn?.call();
          },
          child: Container(
            decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border, width: _border), color: p.surface),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: Stack(fit: StackFit.expand, children: [
                    thumb == null
                        ? const ListingImagePlaceholder()
                        : NetImage(
                            imageUrl: repo.imageUrl(thumb),
                            fit: BoxFit.cover,
                            fadeInDuration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
                            placeholder: (_, __) => const Skeleton(radius: 0),
                            errorWidget: (_, __, ___) => const ListingImagePlaceholder(),
                          ),
                    if (hidden)
                      Positioned(
                        left: Space.sm,
                        top: Space.sm,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
                          decoration: BoxDecoration(color: p.ink, borderRadius: Radii.rSm),
                          child: Text(listing.status == 'sold' ? 'Sold' : listing.status == 'archived' ? 'Archived' : 'Hidden', style: context.text.labelMedium?.copyWith(color: p.bg)),
                        ),
                      ),
                    if (listing.isFavorite)
                      Positioned(right: Space.sm, top: Space.sm, child: AppIcon(AppIcons.heart, size: 22, color: Brand.orange, filled: true)),
                  ]),
                ),
                SizedBox(
                  height: infoHeight(scaler),
                  child: Padding(
                    padding: const EdgeInsets.all(Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: _titleBox(scaler),
                          child: Text(
                            listing.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            strutStyle: strut(_titleSize, _titleLine),
                            style: context.text.titleSmall?.copyWith(height: _titleLine),
                          ),
                        ),
                        const SizedBox(height: _gapTitlePrice),
                        SizedBox(
                          height: _priceBox(scaler),
                          child: Text(price, maxLines: 1, overflow: TextOverflow.ellipsis, strutStyle: strut(_priceSize, _textLine), style: style(context.text.titleSmall, _priceSize, FontWeight.w700, p.link)),
                        ),
                        const SizedBox(height: _gapPriceMeta),
                        SizedBox(
                          height: _metaBox(scaler),
                          child: Row(children: [
                            Expanded(
                              child: Row(children: [
                                if (seller != null) ...[
                                  UserAvatar(name: seller, path: listing.sellerAvatar, size: _avatarSize),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(seller, maxLines: 1, overflow: TextOverflow.ellipsis, strutStyle: strut(_metaSize, _textLine), style: style(context.text.bodySmall, _metaSize, null, null)),
                                  ),
                                ],
                                if (listing.sellerVerified) ...[if (seller != null) const SizedBox(width: 4), const AppIconVerified()],
                              ]),
                            ),
                            if (distance != null) ...[
                              const SizedBox(width: 6),
                              Text(distance, maxLines: 1, strutStyle: strut(_metaSize, _textLine), style: style(context.text.bodySmall, _metaSize, null, null)),
                            ],
                          ]),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One horizontal row of cards. Every card has the same size, and the row is exactly as tall as the cards
/// (plus a little air), so rows never clip or overflow on any phone or font size. Pass null [items]
/// to show placeholder cards of the same size while loading.
class ListingRail extends StatelessWidget {
  const ListingRail({super.key, required this.items, this.onReturn, this.placeholders = 4, this.padding = const EdgeInsets.symmetric(horizontal: Space.lg)});

  final List<Listing>? items;
  final VoidCallback? onReturn;
  final int placeholders;
  final EdgeInsets padding;

  /// Card width: a little wider on tablets.
  static double cardWidth(BuildContext context) => MediaQuery.sizeOf(context).width >= 600 ? 184 : 160;

  @override
  Widget build(BuildContext context) {
    final w = cardWidth(context);
    final h = ListingCard.heightFor(w, ListingCard.scalerOf(context));
    final list = items;
    return SizedBox(
      height: h + Space.sm * 2,
      child: RailArrows(
        label: 'listings',
        builder: (context, controller) => ListView.separated(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: padding.copyWith(top: Space.sm, bottom: Space.sm),
          itemCount: list?.length ?? placeholders,
          separatorBuilder: (_, __) => const SizedBox(width: Space.md),
          itemBuilder: (_, i) => SizedBox(
            width: w,
            height: h,
            child: list == null ? const Skeleton() : ListingCard(listing: list[i], onReturn: onReturn),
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
