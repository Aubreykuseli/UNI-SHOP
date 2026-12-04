import 'package:flutter/foundation.dart';

import '../../features/home/data/listings_repository.dart';
import '../di/service_locator.dart';
import 'offline_cache.dart';

/// Listings the person opened, newest first, kept on the phone only (never sent to the server).
/// Stored under a per person cache key, so it is wiped on sign out like the other saved copies.
abstract final class RecentlyViewed {
  static const maxItems = 12;
  static const _key = 'recently_viewed';

  /// Bumps whenever the list changes, so Home can refresh its row.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static String _storageKey(OfflineCache c) => c.userKey(_key);

  static List<Listing> read() {
    final c = locator<OfflineCache>();
    final saved = c.list(_storageKey(c));
    if (saved == null) return const [];
    try {
      return saved.map(Listing.fromMap).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Call when a listing detail has loaded. Your own listings and ones that are not live are skipped.
  static Future<void> record(ListingDetail d) async {
    if (d.isOwner || d.status != 'active') return;
    final c = locator<OfflineCache>();
    final item = Listing(
      id: d.id,
      title: d.title,
      price: d.price,
      currency: (d.raw['currency'] as String?) ?? 'MWK',
      negotiable: d.negotiable,
      type: d.type,
      imagePaths: d.imagePaths,
      thumbPaths: d.thumbPaths,
      createdAt: d.createdAt,
      sellerVerified: d.sellerVerified,
      isFavorite: false, // the heart is not kept here; it could be out of date
      status: d.status,
      sellerName: (d.raw['seller'] as Map?)?['name'] as String?,
      sellerAvatar: (d.raw['seller'] as Map?)?['avatar_path'] as String?,
    );
    final next = [item, ...read().where((l) => l.id != d.id)].take(maxItems).toList();
    await c.put(_storageKey(c), [for (final l in next) l.toMap()]);
    changes.value++;
  }

  static Future<void> clear() async {
    final c = locator<OfflineCache>();
    await c.put(_storageKey(c), <Map<String, dynamic>>[]);
    changes.value++;
  }
}
