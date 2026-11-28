import 'listings_repository.dart';

/// A trending listing for the Home hero carousel: the card fields plus what the panel shows.
class HeroListing {
  const HeroListing({required this.listing, this.sellerName, this.campus});

  final Listing listing;
  final String? sellerName;

  /// Campus name, or the college when the listing has no campus.
  final String? campus;

  /// The stored full size photo (not the thumbnail), or null when the listing has none.
  String? get photoPath => listing.imagePaths.isNotEmpty ? listing.imagePaths.first : null;

  Map<String, dynamic> toMap() => {...listing.toMap(), 'seller_name': sellerName, 'campus': campus};

  factory HeroListing.fromMap(Map<String, dynamic> m) => HeroListing(
        listing: Listing.fromMap(m),
        sellerName: _clean(m['seller_name']),
        campus: _clean(m['campus']),
      );

  static String? _clean(Object? v) {
    final t = (v as String?)?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}

/// Picks the slides from a list already in "most popular" order.
/// Keeps the ranking, but guarantees a mix: when both types exist, up to two of each make the cut
/// before the remaining slots go to the best ranked items. Items without a photo are skipped.
List<HeroListing> pickHeroMix(List<HeroListing> ranked, {int count = 5}) {
  final withPhoto = ranked.where((h) => h.photoPath != null).toList();
  if (withPhoto.length <= count) return withPhoto;

  final chosen = <int>{};
  for (final type in const ['product', 'service']) {
    var taken = 0;
    for (var i = 0; i < withPhoto.length && taken < 2 && chosen.length < count; i++) {
      if (withPhoto[i].listing.type == type) {
        chosen.add(i);
        taken++;
      }
    }
  }
  for (var i = 0; i < withPhoto.length && chosen.length < count; i++) {
    chosen.add(i);
  }
  final order = chosen.toList()..sort();
  return [for (final i in order) withPhoto[i]];
}
