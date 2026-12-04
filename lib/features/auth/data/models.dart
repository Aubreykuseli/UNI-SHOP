import '../../../core/utils/text_case.dart';

enum AppRole {
  buyer,
  seller;

  static AppRole? parse(String? v) {
    for (final r in AppRole.values) {
      if (r.name == v) return r;
    }
    return null;
  }
}

enum Gender {
  male('male', 'Male'),
  female('female', 'Female'),
  other('other', 'Other'),
  preferNotToSay('prefer_not_to_say', 'Prefer not to say');

  const Gender(this.wire, this.label);
  final String wire;
  final String label;

  static Gender? parse(String? v) {
    for (final g in Gender.values) {
      if (g.wire == v) return g;
    }
    return null;
  }
}

/// Youngest age allowed to sign up.
const minSignupAge = 16;

/// `yyyy-MM-dd`, the form the database and the sign up function expect.
String dateOnly(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

enum VerificationStatus {
  notVerified('not_verified'),
  pending('pending'),
  verified('verified'),
  rejected('rejected');

  const VerificationStatus(this.wire);
  final String wire;

  static VerificationStatus parse(String? v) =>
      VerificationStatus.values.firstWhere((s) => s.wire == v, orElse: () => VerificationStatus.notVerified);
}

class Profile {
  const Profile({
    required this.id,
    this.username,
    this.fullName,
    this.phone,
    this.bio,
    this.gender,
    this.dateOfBirth,
    this.avatarPath,
    this.coverPath,
    this.showUniversity = true,
    this.allowRecommendations = true,
    this.role,
    this.collegeId,
    this.campusId,
    this.collegeName,
    this.campusName,
    this.sellerDisplayName,
    this.sellerWhatsapp,
    this.sellerMeetingArea,
    this.sellerCategoryIds = const [],
    this.verification = VerificationStatus.notVerified,
    this.profileCompleted = false,
    this.createdAt,
  });

  final String id;
  final String? username;
  final String? fullName;
  final String? phone;
  final String? bio;
  final Gender? gender;
  final DateTime? dateOfBirth;
  final String? avatarPath;
  final String? coverPath;
  final bool showUniversity;
  final bool allowRecommendations;
  final AppRole? role;
  final String? collegeId;
  final String? campusId;
  final String? collegeName;
  final String? campusName;
  final String? sellerDisplayName;
  final String? sellerWhatsapp;
  final String? sellerMeetingArea;
  final List<String> sellerCategoryIds;
  final VerificationStatus verification;
  final bool profileCompleted;
  final DateTime? createdAt;

  bool get isSeller => role == AppRole.seller;

  String get displayName =>
      (isSeller && (sellerDisplayName ?? '').isNotEmpty ? sellerDisplayName : fullName) ?? username ?? 'Student';


  factory Profile.fromMap(Map<String, dynamic> m) {
    final college = m['colleges'] as Map<String, dynamic>?;
    final campus = m['campuses'] as Map<String, dynamic>?;
    return Profile(
      id: m['id'] as String,
      username: m['username'] as String?,
      fullName: m['full_name'] as String?,
      phone: m['phone'] as String?,
      bio: m['bio'] as String?,
      gender: Gender.parse(m['gender'] as String?),
      dateOfBirth: m['date_of_birth'] == null ? null : DateTime.tryParse(m['date_of_birth'] as String),
      avatarPath: m['avatar_path'] as String?,
      coverPath: m['cover_path'] as String?,
      showUniversity: (m['show_university'] as bool?) ?? true,
      allowRecommendations: (m['allow_recommendations'] as bool?) ?? true,
      role: AppRole.parse(m['role'] as String?),
      collegeId: m['college_id'] as String?,
      campusId: m['campus_id'] as String?,
      collegeName: college?['name'] as String?,
      campusName: campus?['name'] as String?,
      sellerDisplayName: m['seller_display_name'] as String?,
      sellerWhatsapp: m['seller_whatsapp'] as String?,
      sellerMeetingArea: m['seller_meeting_area'] as String?,
      sellerCategoryIds: ((m['seller_category_ids'] as List?) ?? const []).map((e) => e.toString()).toList(),
      verification: VerificationStatus.parse(m['verification_status'] as String?),
      profileCompleted: (m['profile_completed'] as bool?) ?? false,
      createdAt: m['created_at'] == null ? null : DateTime.parse(m['created_at'] as String).toLocal(),
    );
  }
}

class Campus {
  const Campus({required this.id, required this.name, this.city});
  final String id;
  final String name;
  final String? city;
}

class College {
  const College({required this.id, required this.name, this.shortName, required this.campuses});
  final String id;
  final String name;
  final String? shortName;
  final List<Campus> campuses;

  String get label => shortName == null || shortName!.isEmpty ? name : '$name ($shortName)';

  factory College.fromMap(Map<String, dynamic> m) {
    final campuses = ((m['campuses'] as List?) ?? const [])
        .map((c) => Campus(id: c['id'] as String, name: c['name'] as String, city: c['city'] as String?))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return College(
      id: m['id'] as String,
      name: m['name'] as String,
      shortName: m['short_name'] as String?,
      campuses: campuses,
    );
  }
}

class Category {
  const Category({required this.id, required this.name, required this.slug});
  final String id;
  final String name;
  final String slug;
}

class SellerDetails {
  const SellerDetails({
    required this.displayName,
    required this.whatsapp,
    this.meetingArea,
    required this.categoryIds,
  });

  final String displayName;
  final String whatsapp; // E.164
  final String? meetingArea;
  final List<String> categoryIds;

  Map<String, dynamic> toProfileMap() => {
        'seller_display_name': properName(displayName),
        'seller_whatsapp': whatsapp,
        'seller_meeting_area': (meetingArea ?? '').trim().isEmpty ? null : meetingArea!.trim(),
        'seller_category_ids': categoryIds,
        'seller_setup_completed': true,
      };
}

/// What anyone can see about a person (from the public_profile database function).
class PublicProfile {
  const PublicProfile(this.raw);
  final Map<String, dynamic> raw;

  String get id => raw['id'] as String;
  String get name => (raw['name'] as String?) ?? 'Student';
  String? get username => raw['username'] as String?;
  String? get bio => raw['bio'] as String?;
  String? get avatarPath => raw['avatar_path'] as String?;
  String? get coverPath => raw['cover_path'] as String?;
  bool get verified => (raw['verified'] as bool?) ?? false;
  bool get isSeller => (raw['is_seller'] as bool?) ?? false;
  DateTime? get joined => raw['joined'] == null ? null : DateTime.parse(raw['joined'] as String).toLocal();
  String? get college => raw['college'] as String?;
  String? get campus => raw['campus'] as String?;
  double get ratingAvg => ((raw['rating_avg'] as num?) ?? 0).toDouble();
  int get ratingCount => (raw['rating_count'] as int?) ?? 0;
  int get recommendCount => (raw['recommend_count'] as int?) ?? 0;
  int get listingCount => (raw['listing_count'] as int?) ?? 0;
  bool get isMe => (raw['is_me'] as bool?) ?? false;
  bool get iRecommend => (raw['i_recommend'] as bool?) ?? false;
  bool get allowRecommendations => (raw['allow_recommendations'] as bool?) ?? true;
  bool get canRecommend => (raw['can_recommend'] as bool?) ?? false;
  bool get iBlocked => (raw['i_blocked'] as bool?) ?? false;
}

/// Someone I have blocked (from the my_blocked_users database function).
class BlockedUser {
  const BlockedUser({required this.userId, required this.name, this.username, this.avatarPath, required this.verified, required this.blockedAt});
  final String userId;
  final String name;
  final String? username;
  final String? avatarPath;
  final bool verified;
  final DateTime blockedAt;

  factory BlockedUser.fromMap(Map<String, dynamic> m) => BlockedUser(
        userId: m['user_id'] as String,
        name: (m['name'] as String?) ?? 'Student',
        username: m['username'] as String?,
        avatarPath: m['avatar_path'] as String?,
        verified: (m['verified'] as bool?) ?? false,
        blockedAt: DateTime.parse(m['blocked_at'] as String).toLocal(),
      );
}

class Recommender {
  const Recommender({required this.userId, required this.name, this.username, this.avatarPath, required this.verified, required this.createdAt});
  final String userId;
  final String name;
  final String? username;
  final String? avatarPath;
  final bool verified;
  final DateTime createdAt;

  factory Recommender.fromMap(Map<String, dynamic> m) => Recommender(
        userId: m['user_id'] as String,
        name: (m['name'] as String?) ?? 'Student',
        username: m['username'] as String?,
        avatarPath: m['avatar_path'] as String?,
        verified: (m['verified'] as bool?) ?? false,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      );
}
