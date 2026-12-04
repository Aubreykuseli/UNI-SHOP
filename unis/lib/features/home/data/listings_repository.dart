import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/services/offline_cache.dart';
import '../../auth/data/models.dart';
import '../../../core/utils/errors.dart';
import 'hero_listing.dart';
import 'top_seller.dart';
import 'social_proof.dart';

/// A listing as shown on cards and lists (from the listing_card database type).
class Listing {
  const Listing({
    required this.id,
    required this.title,
    required this.price,
    required this.currency,
    required this.negotiable,
    required this.type,
    required this.imagePaths,
    required this.thumbPaths,
    required this.createdAt,
    required this.sellerVerified,
    required this.isFavorite,
    this.distanceKm,
    this.sortKey,
    this.status,
    this.sellerName,
    this.sellerAvatar,
  });

  final String id;
  final String title;
  final num? price;
  final String currency;
  final bool negotiable;
  final String type;
  final List<String> imagePaths;
  final List<String> thumbPaths;
  final DateTime createdAt;
  final bool sellerVerified;
  final bool isFavorite;
  final double? distanceKm;
  final double? sortKey;
  final String? status;

  /// Seller display name and avatar path, shown on the card. Null when not known.
  final String? sellerName;
  final String? sellerAvatar;

  Map<String, dynamic> toMap() => {
        'id': id, 'title': title, 'price': price, 'currency': currency, 'negotiable': negotiable, 'type': type,
        'image_paths': imagePaths, 'thumb_paths': thumbPaths, 'created_at': createdAt.toUtc().toIso8601String(),
        'seller_verified': sellerVerified, 'is_favorite': isFavorite, 'distance_km': distanceKm, 'sort_key': sortKey, 'status': status,
        'seller_name': sellerName, 'seller_avatar': sellerAvatar,
      };

  factory Listing.fromMap(Map<String, dynamic> m) => Listing(
        id: m['id'] as String,
        title: m['title'] as String,
        price: m['price'] as num?,
        currency: (m['currency'] as String?) ?? 'MWK',
        negotiable: (m['negotiable'] as bool?) ?? false,
        type: (m['type'] as String?) ?? 'product',
        imagePaths: ((m['image_paths'] as List?) ?? const []).cast<String>(),
        thumbPaths: ((m['thumb_paths'] as List?) ?? const []).cast<String>(),
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        sellerVerified: (m['seller_verified'] as bool?) ?? false,
        isFavorite: (m['is_favorite'] as bool?) ?? false,
        distanceKm: (m['distance_km'] as num?)?.toDouble(),
        sortKey: (m['sort_key'] as num?)?.toDouble(),
        status: m['status'] as String?,
        sellerName: (m['seller_name'] as String?)?.trim().isEmpty ?? true ? null : (m['seller_name'] as String).trim(),
        sellerAvatar: m['seller_avatar'] as String?,
      );
}

enum SortOrder {
  newest('newest', 'Newest'),
  priceAsc('price_asc', 'Price: low to high'),
  priceDesc('price_desc', 'Price: high to low'),
  popular('popular', 'Most popular'),
  nearest('nearest', 'Nearest');

  const SortOrder(this.wire, this.label);
  final String wire;
  final String label;
}

/// How many products and services there are in some set of listings.
class TypeCount {
  const TypeCount({this.products = 0, this.services = 0});
  final int products;
  final int services;
  int get total => products + services;

  int forType(String? type) => switch (type) {
        'product' => products,
        'service' => services,
        _ => total,
      };
}

class ListingFilters {
  const ListingFilters({
    this.query = '',
    this.categoryId,
    this.categoryName,
    this.collegeId,
    this.collegeName,
    this.campusId,
    this.campusName,
    this.minPrice,
    this.maxPrice,
    this.condition,
    this.type,
    this.verifiedOnly = false,
    this.negotiableOnly = false,
    this.postedWithinDays,
    this.sort = SortOrder.newest,
  });

  final String query;
  final String? categoryId;
  final String? categoryName;
  final String? collegeId;
  final String? collegeName;
  final String? campusId;
  final String? campusName;
  final num? minPrice;
  final num? maxPrice;
  final String? condition;
  final String? type;
  final bool verifiedOnly;
  final bool negotiableOnly;

  /// Only listings posted in the last N days (1, 7 or 30), or null for any time.
  final int? postedWithinDays;
  final SortOrder sort;

  ListingFilters copyWith({
    String? query,
    Object? categoryId = _keep,
    Object? categoryName = _keep,
    Object? collegeId = _keep,
    Object? collegeName = _keep,
    Object? campusId = _keep,
    Object? campusName = _keep,
    Object? minPrice = _keep,
    Object? maxPrice = _keep,
    Object? condition = _keep,
    Object? type = _keep,
    bool? verifiedOnly,
    bool? negotiableOnly,
    Object? postedWithinDays = _keep,
    SortOrder? sort,
  }) =>
      ListingFilters(
        query: query ?? this.query,
        categoryId: identical(categoryId, _keep) ? this.categoryId : categoryId as String?,
        categoryName: identical(categoryName, _keep) ? this.categoryName : categoryName as String?,
        collegeId: identical(collegeId, _keep) ? this.collegeId : collegeId as String?,
        collegeName: identical(collegeName, _keep) ? this.collegeName : collegeName as String?,
        campusId: identical(campusId, _keep) ? this.campusId : campusId as String?,
        campusName: identical(campusName, _keep) ? this.campusName : campusName as String?,
        minPrice: identical(minPrice, _keep) ? this.minPrice : minPrice as num?,
        maxPrice: identical(maxPrice, _keep) ? this.maxPrice : maxPrice as num?,
        condition: identical(condition, _keep) ? this.condition : condition as String?,
        type: identical(type, _keep) ? this.type : type as String?,
        verifiedOnly: verifiedOnly ?? this.verifiedOnly,
        negotiableOnly: negotiableOnly ?? this.negotiableOnly,
        postedWithinDays: identical(postedWithinDays, _keep) ? this.postedWithinDays : postedWithinDays as int?,
        sort: sort ?? this.sort,
      );

  static const Object _keep = Object();

  /// Number of filters set, not counting the text query.
  int get activeCount =>
      [categoryId, collegeId, campusId, minPrice, maxPrice, condition, type, postedWithinDays].where((e) => e != null).length +
      (verifiedOnly ? 1 : 0) +
      (negotiableOnly ? 1 : 0) +
      (sort != SortOrder.newest ? 1 : 0);

  bool get isEmpty => activeCount == 0 && query.trim().isEmpty;
}

class ListingDetail {
  const ListingDetail(this.raw);
  final Map<String, dynamic> raw;

  String get id => raw['id'] as String;
  String get type => raw['type'] as String;
  String get title => raw['title'] as String;
  String? get description => raw['description'] as String?;
  num? get price => raw['price'] as num?;
  bool get negotiable => (raw['negotiable'] as bool?) ?? false;
  String? get condition => raw['condition'] as String?;
  String? get pricingModel => raw['pricing_model'] as String?;
  int? get quantity => raw['quantity'] as int?;
  String? get availability => raw['availability'] as String?;
  String get status => raw['status'] as String;
  DateTime get createdAt => DateTime.parse(raw['created_at'] as String).toLocal();
  double? get latitude => (raw['latitude'] as num?)?.toDouble();
  double? get longitude => (raw['longitude'] as num?)?.toDouble();
  String? get locationLabel => raw['location_label'] as String?;
  List<String> get imagePaths => ((raw['image_paths'] as List?) ?? const []).cast<String>();
  List<String> get thumbPaths => ((raw['thumb_paths'] as List?) ?? const []).cast<String>();
  String? get categoryId => raw['category_id'] as String?;
  String? get subcategoryId => raw['subcategory_id'] as String?;
  String? get category => raw['category'] as String?;
  String? get subcategory => raw['subcategory'] as String?;
  String? get college => raw['college'] as String?;
  String? get campus => raw['campus'] as String?;
  bool get isOwner => (raw['is_owner'] as bool?) ?? false;
  bool get isFavorite => (raw['is_favorite'] as bool?) ?? false;
  Map<String, dynamic> get seller => raw['seller'] as Map<String, dynamic>;
  String get sellerId => seller['id'] as String;
  String get sellerName => (seller['name'] as String?) ?? 'Seller';
  bool get sellerVerified => (seller['verified'] as bool?) ?? false;
  String? get sellerAvatar => seller['avatar_path'] as String?;
  double get ratingAvg => ((seller['rating_avg'] as num?) ?? 0).toDouble();
  int get ratingCount => (seller['rating_count'] as int?) ?? 0;
  DateTime? get sellerJoined =>
      seller['joined'] == null ? null : DateTime.parse(seller['joined'] as String).toLocal();
}

class ReviewItem {
  const ReviewItem({required this.id, required this.reviewerId, required this.rating, this.comment, required this.createdAt, required this.name, required this.verified, this.avatarPath, this.verifiedPurchase = false});
  final String id;
  final String reviewerId;
  final int rating;
  final String? comment;
  final DateTime createdAt;
  final String name;
  final bool verified;

  /// The reviewer's photo, or null: then the initials show.
  final String? avatarPath;

  /// The review belongs to a purchase the buyer confirmed.
  final bool verifiedPurchase;

  factory ReviewItem.fromMap(Map<String, dynamic> m) => ReviewItem(
        id: m['id'] as String,
        reviewerId: m['reviewer_id'] as String,
        rating: m['rating'] as int,
        comment: m['comment'] as String?,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        name: (m['reviewer_name'] as String?) ?? 'Student',
        verified: (m['reviewer_verified'] as bool?) ?? false,
        avatarPath: m['reviewer_avatar'] as String?,
        verifiedPurchase: (m['verified_purchase'] as bool?) ?? false,
      );
}

class ListingsRepository {
  ListingsRepository(this._client);
  final SupabaseClient _client;

  static const pageSize = 20;

  String imageUrl(String path) => _client.storage.from('listings').getPublicUrl(path);

  Future<List<Listing>> search(
    ListingFilters f, {
    Listing? after,
    double? lat,
    double? lng,
    int limit = pageSize,
    String? owner,
  }) async {
    final rows = await _client.rpc('search_listings', params: {
      'p_query': f.query.trim().isEmpty ? null : f.query.trim(),
      'p_category': f.categoryId,
      'p_college': f.collegeId,
      'p_campus': f.campusId,
      'p_min_price': f.minPrice,
      'p_max_price': f.maxPrice,
      'p_condition': f.condition,
      'p_type': f.type,
      'p_verified_only': f.verifiedOnly,
      'p_sort': f.sort.wire,
      'p_lat': lat,
      'p_lng': lng,
      'p_after_key': after?.sortKey,
      'p_after_id': after?.id,
      'p_limit': limit,
      'p_owner': owner,
      'p_negotiable': f.negotiableOnly,
      'p_posted_within': f.postedWithinDays,
    }) as List;
    return rows.map((r) => Listing.fromMap(r as Map<String, dynamic>)).toList();
  }

  /// Trending listings for the Home hero carousel, in "most popular" order (up to 20; the carousel
  /// picks five). Falls back to the plain popular search, without seller and campus, if the
  /// hero_listings function is not available yet.
  Future<List<HeroListing>> heroCandidates({String? collegeId, String? categoryId}) async {
    try {
      final res = await _client.rpc('hero_listings', params: {'p_college': collegeId, 'p_category': categoryId, 'p_limit': 20}) as List;
      return res.map((r) => HeroListing.fromMap(Map<String, dynamic>.from(r as Map))).toList();
    } catch (e) {
      debugPrint('[hero] hero_listings failed, using plain popular search: ${e.runtimeType}: $e');
      final rows = await search(ListingFilters(sort: SortOrder.popular, collegeId: collegeId, categoryId: categoryId), limit: 20);
      return [for (final l in rows) HeroListing(listing: l)];
    }
  }

  /// Trusted sellers with live listings: verified first, then by reviews, then by listing count.
  Future<List<TopSeller>> topSellers({String? collegeId, int limit = 10}) async {
    final res = await _client.rpc('top_sellers', params: {'p_college': collegeId, 'p_limit': limit}) as List;
    return res.map((r) => TopSeller.fromMap(Map<String, dynamic>.from(r as Map))).toList();
  }

  /// Live numbers and a few real reviews for the website home page (guests).
  Future<SocialProof> socialProof() async {
    final res = await _client.rpc('social_proof', params: {'p_reviews': 3});
    return SocialProof.fromMap(Map<String, dynamic>.from(res as Map));
  }

  /// Member count and a few real faces for the sign in, sign up and onboarding screens.
  Future<CommunityProof> communityProof({int faces = 6}) async {
    final res = await _client.rpc('community_proof', params: {'p_limit': faces});
    return CommunityProof.fromMap(Map<String, dynamic>.from(res as Map));
  }

  /// A page of sellers for the Sellers tab. [sort] is 'top', 'new' or 'rating'.
  Future<List<TopSeller>> sellers({String? query, String? collegeId, String sort = 'top', int offset = 0, int limit = 20}) async {
    final res = await _client.rpc('list_sellers', params: {
      'p_query': query,
      'p_college': collegeId,
      'p_sort': sort,
      'p_offset': offset,
      'p_limit': limit,
    }) as List;
    return res.map((r) => TopSeller.fromMap(Map<String, dynamic>.from(r as Map))).toList();
  }

  /// Products and services per top level category (what a buyer can see right now).
  Future<Map<String, TypeCount>> categoryCounts({String? collegeId}) async {
    final rows = await _client.rpc('category_listing_counts', params: {'p_college': collegeId}) as List;
    return {
      for (final r in rows)
        (r as Map)['category_id'] as String: TypeCount(products: (r['products'] as num?)?.toInt() ?? 0, services: (r['services'] as num?)?.toInt() ?? 0),
    };
  }

  /// Totals behind the All / Products / Services switch.
  Future<TypeCount> typeTotals({String? collegeId, String? categoryId}) async {
    final rows = await _client.rpc('listing_type_totals', params: {'p_college': collegeId, 'p_category': categoryId}) as List;
    if (rows.isEmpty) return const TypeCount();
    final r = rows.first as Map;
    return TypeCount(products: (r['products'] as num?)?.toInt() ?? 0, services: (r['services'] as num?)?.toInt() ?? 0);
  }

  Future<List<String>> suggestions(String q) async {
    final rows = await _client.rpc('search_suggestions', params: {'p_query': q}) as List;
    return rows.map((e) => e.toString()).toList();
  }

  Future<ListingDetail?> detail(String id) async {
    final res = await _client.rpc('get_listing_detail', params: {'p_id': id});
    return res == null ? null : ListingDetail(Map<String, dynamic>.from(res as Map));
  }

  /// Listings related to [d]: the same kind (product or service) in the same category first, then the rest of
  /// that category if there are only a few. Never includes [d] itself. Falls back to the server's own list when
  /// the listing has no category.
  Future<List<Listing>> relatedFor(ListingDetail d, {int limit = 10}) async {
    final categoryId = d.categoryId;
    if (categoryId == null) return related(d.id);
    final out = <Listing>[];
    final seen = <String>{d.id};
    void add(List<Listing> rows) {
      for (final l in rows) {
        if (out.length >= limit) return;
        if (seen.add(l.id)) out.add(l);
      }
    }

    // Same category and same kind first (a product shows products, a service shows services).
    try {
      add(await search(ListingFilters(categoryId: categoryId, type: d.type, sort: SortOrder.popular), limit: limit + 2));
    } catch (_) {/* try the next step */}
    // Only a few: fill up with the rest of the category.
    if (out.length < 4) {
      try {
        add(await search(ListingFilters(categoryId: categoryId, sort: SortOrder.popular), limit: limit + 2));
      } catch (_) {/* use what we have */}
    }
    // Still nothing: the server's own suggestions.
    if (out.isEmpty) {
      try {
        add(await related(d.id));
      } catch (_) {/* nothing related */}
    }
    return out;
  }

  Future<List<Listing>> related(String id) async {
    final rows = await _client.rpc('related_listings', params: {'p_id': id, 'p_limit': 8}) as List;
    return rows.map((r) => Listing.fromMap(r as Map<String, dynamic>)).toList();
  }

  Future<List<Listing>> favorites({Listing? after}) async {
    final rows = await _client.rpc('favorite_listings', params: {
      'p_after_key': after?.sortKey,
      'p_after_id': after?.id,
      'p_limit': pageSize,
    }) as List;
    return rows.map((r) => Listing.fromMap(r as Map<String, dynamic>)).toList();
  }



  Future<String?> sellerContact(String listingId) async {
    final res = await _client.rpc('get_seller_contact', params: {'p_listing': listingId});
    return res as String?;
  }

  Future<List<ReviewItem>> reviews(String sellerId, {DateTime? after, int limit = 10}) async {
    final rows = await _client.rpc('seller_reviews', params: {
      'p_seller': sellerId,
      'p_after': after?.toUtc().toIso8601String(),
      'p_limit': limit,
    }) as List;
    return rows.map((r) => ReviewItem.fromMap(r as Map<String, dynamic>)).toList();
  }

  Future<void> report({required String targetType, required String targetId, required String reason, String? details}) async {
    await _client.from('reports').insert({
      'reporter_id': _client.auth.currentUser!.id,
      'target_type': targetType,
      'target_id': targetId,
      'reason': reason,
      'details': (details ?? '').trim().isEmpty ? null : details!.trim(),
    });
  }

  /// The owner's own listings, including ones hidden because the plan ended.
  Future<List<Listing>> mine({Listing? after}) async {
    var q = _client
        .from('listings')
        .select('id, title, price, currency, negotiable, type, image_paths, thumb_paths, created_at, status')
        .eq('owner_id', _client.auth.currentUser!.id)
        .neq('status', 'draft');
    if (after != null) {
      final ts = after.createdAt.toUtc().toIso8601String();
      q = q.or('created_at.lt.$ts,and(created_at.eq.$ts,id.lt.${after.id})');
    }
    final rows = await q.order('created_at', ascending: false).order('id', ascending: false).limit(pageSize);
    final me = session.profile;
    return rows
        .map<Listing>((r) => Listing.fromMap({
              ...r,
              'seller_verified': me?.verification == VerificationStatus.verified,
              'is_favorite': false,
              'seller_name': me?.displayName,
              'seller_avatar': me?.avatarPath,
            }))
        .toList();
  }

  /// Applies an edit to a published listing (the owner only; RLS enforces it).
  Future<void> update(String id, Map<String, dynamic> values) async {
    final rows = await _client.from('listings').update(values).eq('id', id).select('id');
    if ((rows as List).isEmpty) throw const AppException('Your changes were not saved. Sign in again, then try again.');
  }

  Future<void> removeFiles(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _client.storage.from('listings').remove(paths);
    } catch (_) {/* the cleanup job removes leftovers */}
  }

  Future<void> setStatus(String id, String status) async {
    final rows = await _client.from('listings').update({'status': status}).eq('id', id).select('id');
    if ((rows as List).isEmpty) throw const AppException('That change was not saved. Try again.');
  }

  Future<void> delete(String id) async {
    final row = await _client.from('listings').select('image_paths, thumb_paths').eq('id', id).maybeSingle();
    await _client.from('listings').delete().eq('id', id);
    final paths = [
      ...((row?['image_paths'] as List?) ?? const []).cast<String>(),
      ...((row?['thumb_paths'] as List?) ?? const []).cast<String>(),
    ];
    if (paths.isNotEmpty) {
      try {
        await _client.storage.from('listings').remove(paths);
      } catch (_) {/* the cleanup job removes leftovers */}
    }
  }
}

enum FeedStatus { loading, ready, loadingMore, error }

/// Cursor paginated list state. Give it a loader that returns the page after [last].
class ListingFeedController extends ChangeNotifier {
  ListingFeedController(this._loader, {this.cacheKey, this.cache});

  final Future<List<Listing>> Function(Listing? last) _loader;

  /// When set, the first page is saved so the list still opens without a connection.
  final String? cacheKey;
  final OfflineCache? cache;

  /// True when the list on screen came from the saved copy, not the server.
  bool fromCache = false;

  final List<Listing> items = [];
  FeedStatus status = FeedStatus.loading;
  bool hasMore = true;
  int _generation = 0;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Set by a screen while the person is scrolled down the list. Quiet refreshes then wait in
  /// [hasStaged] instead of moving the cards under their thumb; [applyStaged] shows them.
  bool holdUpdates = false;
  List<Listing>? _staged;
  bool _stagedHasMore = false;
  bool _silentBusy = false;
  bool _silentDirty = false;

  /// A newer list is waiting because the person is reading further down.
  bool get hasStaged => _staged != null;

  static String _signature(Iterable<Listing> l) => jsonEncode([for (final x in l) x.toMap()]);

  /// Reloads from the server without any loading state, so cards update in place with no flicker.
  /// If the person had scrolled through several pages they are all reloaded (up to six), so the list
  /// does not jump. Does nothing if nothing changed. Safe to call as often as needed.
  Future<void> refreshSilently() async {
    if (_disposed) return;
    if (status == FeedStatus.loading) return; // a full load is already under way and will be fresh
    if (status == FeedStatus.error) return refresh(); // nothing to keep on screen, so show the normal load
    if (status == FeedStatus.loadingMore || _silentBusy) {
      _silentDirty = true;
      return;
    }
    _silentBusy = true;
    final gen = _generation;
    try {
      final want = items.length;
      final fresh = <Listing>[];
      Listing? cursor;
      var more = true;
      for (var i = 0; i < 6 && more; i++) {
        final page = await _loader(cursor);
        if (gen != _generation || _disposed) return;
        fresh.addAll(page);
        more = page.length >= ListingsRepository.pageSize;
        if (page.isEmpty) break;
        cursor = page.last;
        if (fresh.length >= want) break;
      }
      if (status != FeedStatus.ready) return;
      if (!fromCache && _signature(fresh) == _signature(items)) {
        _staged = null;
        return;
      }
      if (holdUpdates && !fromCache && items.isNotEmpty) {
        _staged = fresh;
        _stagedHasMore = more;
        _notify();
        return;
      }
      _apply(fresh, more);
    } catch (e) {
      debugPrint('[feed] quiet refresh failed: ${e.runtimeType}: $e'); // the list on screen stays as it is
    } finally {
      _silentBusy = false;
      if (_silentDirty && !_disposed) {
        _silentDirty = false;
        unawaited(refreshSilently());
      }
    }
  }

  void _apply(List<Listing> fresh, bool more) {
    items
      ..clear()
      ..addAll(fresh);
    hasMore = more;
    fromCache = false;
    status = FeedStatus.ready;
    _staged = null;
    if (cacheKey != null) cache?.put(cacheKey!, [for (final l in fresh.take(ListingsRepository.pageSize)) l.toMap()]);
    _notify();
  }

  /// Shows the list that was waiting while the person was reading further down.
  void applyStaged() {
    final s = _staged;
    if (s == null) return;
    _apply(s, _stagedHasMore);
  }

  Future<void> refresh() async {
    final gen = ++_generation;
    _staged = null;
    status = FeedStatus.loading;
    hasMore = true;
    _notify();
    try {
      final page = await _loader(null);
      if (gen != _generation) return;
      items
        ..clear()
        ..addAll(page);
      hasMore = page.length >= ListingsRepository.pageSize;
      fromCache = false;
      status = FeedStatus.ready;
      if (cacheKey != null) cache?.put(cacheKey!, [for (final l in page) l.toMap()]);
    } catch (e, st) {
      debugPrint('[feed] refresh failed: ${e.runtimeType}: $e\n$st');
      if (gen != _generation) return;
      final saved = cacheKey == null ? null : cache?.list(cacheKey!);
      if (saved != null && saved.isNotEmpty) {
        items
          ..clear()
          ..addAll(saved.map(Listing.fromMap));
        hasMore = false;
        fromCache = true;
        status = FeedStatus.ready;
      } else {
        status = FeedStatus.error;
      }
    }
    _notify();
  }

  Future<void> loadMore() async {
    if (!hasMore || status != FeedStatus.ready || items.isEmpty) return;
    final gen = _generation;
    status = FeedStatus.loadingMore;
    _notify();
    try {
      final page = await _loader(items.last);
      if (gen != _generation) return;
      items.addAll(page);
      hasMore = page.length >= ListingsRepository.pageSize;
      status = FeedStatus.ready;
    } catch (e) {
      debugPrint('[feed] loadMore failed: ${e.runtimeType}: $e');
      if (gen != _generation) return;
      status = FeedStatus.ready; // keep what we have; the next scroll retries
    }
    _notify();
    if (_silentDirty && !_disposed) {
      _silentDirty = false;
      unawaited(refreshSilently());
    }
  }

  /// Local update used by the favorite heart so the grid reflects it without a reload.
  void setFavorite(String id, bool on) {
    final i = items.indexWhere((l) => l.id == id);
    if (i < 0) return;
    final l = items[i];
    items[i] = Listing(
      id: l.id, title: l.title, price: l.price, currency: l.currency, negotiable: l.negotiable, type: l.type,
      imagePaths: l.imagePaths, thumbPaths: l.thumbPaths, createdAt: l.createdAt, sellerVerified: l.sellerVerified,
      isFavorite: on, distanceKm: l.distanceKm, sortKey: l.sortKey, status: l.status,
      sellerName: l.sellerName, sellerAvatar: l.sellerAvatar,
    );
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
