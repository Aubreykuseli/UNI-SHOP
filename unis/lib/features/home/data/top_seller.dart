/// A seller shown in the Home "Top sellers" row.
class TopSeller {
  const TopSeller({
    required this.id,
    required this.name,
    this.avatarPath,
    required this.verified,
    required this.ratingAvg,
    required this.ratingCount,
    required this.listingCount,
    this.college,
  });

  final String id;
  final String name;
  final String? avatarPath;
  final bool verified;

  /// 0 when there are no reviews yet.
  final double ratingAvg;
  final int ratingCount;
  final int listingCount;

  /// Shown only when the seller chose to show their university.
  final String? college;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'avatar_path': avatarPath,
        'verified': verified,
        'rating_avg': ratingAvg,
        'rating_count': ratingCount,
        'listing_count': listingCount,
        'college': college,
      };

  bool get hasRating => ratingCount > 0 && ratingAvg > 0;

  factory TopSeller.fromMap(Map<String, dynamic> m) => TopSeller(
        id: m['id'] as String,
        name: ((m['name'] as String?) ?? '').trim().isEmpty ? 'Seller' : (m['name'] as String).trim(),
        avatarPath: m['avatar_path'] as String?,
        verified: (m['verified'] as bool?) ?? false,
        ratingAvg: ((m['rating_avg'] as num?) ?? 0).toDouble(),
        ratingCount: (m['rating_count'] as num?)?.toInt() ?? 0,
        listingCount: (m['listing_count'] as num?)?.toInt() ?? 0,
        college: m['college'] as String?,
      );
}
