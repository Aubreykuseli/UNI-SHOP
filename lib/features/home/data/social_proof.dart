/// Real numbers and reviews for the website home page (guests). Comes from the `social_proof` function.
///
/// Small numbers hurt more than they help ("3 sellers"), so each figure only shows once it is big enough
/// ([SocialProofStats.visible]), the strip only shows with at least [SocialProof.minStats] figures, and reviews
/// only show when there are at least [SocialProof.minReviews] good ones. If nothing qualifies the band is hidden.
class SocialProofStats {
  const SocialProofStats({required this.listings, required this.verifiedSellers, required this.universities, required this.deals, required this.reviews});

  final int listings;
  final int verifiedSellers;
  final int universities;
  final int deals;
  final int reviews;

  factory SocialProofStats.fromMap(Map<String, dynamic> m) => SocialProofStats(
        listings: (m['listings'] as num?)?.toInt() ?? 0,
        verifiedSellers: (m['verified_sellers'] as num?)?.toInt() ?? 0,
        universities: (m['universities'] as num?)?.toInt() ?? 0,
        deals: (m['deals'] as num?)?.toInt() ?? 0,
        reviews: (m['reviews'] as num?)?.toInt() ?? 0,
      );

  /// Smallest value worth showing for each figure.
  static const minListings = 20;
  static const minVerifiedSellers = 5;
  static const minUniversities = 2;
  static const minDeals = 10;

  /// Figures that are big enough to show, as (value, label) in display order.
  List<(int, String)> get visible => [
        if (listings >= minListings) (listings, 'Live listings'),
        if (verifiedSellers >= minVerifiedSellers) (verifiedSellers, 'Verified sellers'),
        if (universities >= minUniversities) (universities, 'Universities'),
        if (deals >= minDeals) (deals, 'Completed deals'),
      ];
}

class ProofReview {
  const ProofReview({required this.id, required this.rating, required this.comment, required this.createdAt, required this.name, this.college, this.avatarPath, this.verifiedPurchase = false});

  final String id;
  final int rating;
  final String comment;
  final DateTime createdAt;

  /// First name and last initial ("Grace M.").
  final String name;
  final String? college;

  /// The reviewer's photo, or null: then the initials show.
  final String? avatarPath;
  final bool verifiedPurchase;

  factory ProofReview.fromMap(Map<String, dynamic> m) {
    final college = (m['college'] as String?)?.trim();
    return ProofReview(
      id: m['id'] as String,
      rating: (m['rating'] as num).toInt(),
      comment: (m['comment'] as String).trim(),
      createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      name: (m['reviewer_name'] as String?) ?? 'Student',
      college: (college == null || college.isEmpty) ? null : college,
      avatarPath: m['avatar_path'] as String?,
      verifiedPurchase: (m['verified_purchase'] as bool?) ?? false,
    );
  }
}

class SocialProof {
  const SocialProof({required this.stats, required this.reviews});

  final SocialProofStats stats;
  final List<ProofReview> reviews;

  static const minStats = 2;
  static const minReviews = 3;

  /// The numbers strip shows only with enough real figures.
  bool get showStats => stats.visible.length >= minStats;

  /// Reviews show only when there are enough good ones to look genuine, never a single lonely quote.
  bool get showReviews => reviews.length >= minReviews;

  factory SocialProof.fromMap(Map<String, dynamic> m) => SocialProof(
        stats: SocialProofStats.fromMap(Map<String, dynamic>.from((m['stats'] as Map?) ?? const {})),
        reviews: [
          for (final r in (m['reviews'] as List?) ?? const []) ProofReview.fromMap(Map<String, dynamic>.from(r as Map)),
        ],
      );
}

/// One person in the avatar stack on the sign in and sign up screens: a first name with last initial and a photo
/// path (null: the initials show instead).
class ProofMember {
  const ProofMember({required this.name, this.avatarPath});

  final String name;
  final String? avatarPath;

  factory ProofMember.fromMap(Map<String, dynamic> m) {
    final path = (m['avatar_path'] as String?)?.trim();
    return ProofMember(name: (m['name'] as String?) ?? 'Student', avatarPath: (path == null || path.isEmpty) ? null : path);
  }
}

/// How many students have joined, and a few of them. Comes from the `community_proof` function.
/// Like the other figures it stays hidden until it is big enough ([minMembers]) so it never looks empty.
class CommunityProof {
  const CommunityProof({required this.total, required this.members});

  final int total;
  final List<ProofMember> members;

  static const minMembers = 10;

  bool get show => total >= minMembers && members.isNotEmpty;

  /// People beyond the faces shown.
  int get others => (total - members.length).clamp(0, total);

  /// A figure that is true and tidy: never rounded up. 63 -> 60, 240 -> 200, 1280 -> 1200.
  static int roundDown(int n) {
    if (n < 100) return n - n % 10;
    if (n < 1000) return n - n % 50;
    return n - n % 100;
  }

  factory CommunityProof.fromMap(Map<String, dynamic> m) => CommunityProof(
        total: (m['total'] as num?)?.toInt() ?? 0,
        members: [for (final r in (m['members'] as List?) ?? const []) ProofMember.fromMap(Map<String, dynamic>.from(r as Map))],
      );
}
