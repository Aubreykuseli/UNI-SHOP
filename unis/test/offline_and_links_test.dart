import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uni_shop/core/config/app_config.dart';
import 'package:uni_shop/core/services/app_links_service.dart';
import 'package:uni_shop/core/services/offline_cache.dart';
import 'package:uni_shop/core/utils/errors.dart';
import 'package:uni_shop/core/utils/ids.dart';
import 'package:uni_shop/core/utils/moderation.dart';
import 'package:uni_shop/features/home/data/listings_repository.dart';

import 'helpers.dart';

void main() {
  const id = '3f2b6f0e-6a1c-4d5e-9b7a-1c2d3e4f5a6b';

  group('shared links', () {
    test('https listing and profile links', () {
      final host = AppConfig.shareHost;
      expect(AppLinksService.parse(Uri.parse('https://$host/l/$id')), {'route': 'listing', 'listing_id': id});
      expect(AppLinksService.parse(Uri.parse('https://$host/p/$id')), {'route': 'profile', 'user_id': id});
    });

    test('custom scheme links', () {
      expect(AppLinksService.parse(Uri.parse('${AppConfig.appScheme}://listing/$id')), {'route': 'listing', 'listing_id': id});
      expect(AppLinksService.parse(Uri.parse('${AppConfig.appScheme}://profile/$id')), {'route': 'profile', 'user_id': id});
    });

    test('ignores foreign hosts, bad ids and unknown paths', () {
      expect(AppLinksService.parse(Uri.parse('https://evil.example/l/$id')), isNull);
      expect(AppLinksService.parse(Uri.parse('https://${AppConfig.shareHost}/l/not-a-uuid')), isNull);
      expect(AppLinksService.parse(Uri.parse('https://${AppConfig.shareHost}/x/$id')), isNull);
      expect(AppLinksService.parse(Uri.parse('${AppConfig.appScheme}://settings/$id')), isNull);
    });
  });

  group('offline cache', () {
    test('saves and reads the first page of a list', () async {
      final client = await setUpTestLocator();
      final prefs = await SharedPreferences.getInstance();
      final cache = OfflineCache(prefs, client);
      expect(cache.list('x'), isNull);
      await cache.put('x', [{'a': 1}, {'a': 2}]);
      expect(cache.list('x')!.map((e) => e['a']), [1, 2]);
    });

    test('clears only signed-in data on sign out', () async {
      final client = await setUpTestLocator();
      final prefs = await SharedPreferences.getInstance();
      final cache = OfflineCache(prefs, client);
      await cache.put(cache.userKey('conversations'), [{'id': 'c'}]);
      await cache.put('categories', [{'id': 'k'}]);
      await cache.clearUserData();
      expect(cache.list(cache.userKey('conversations')), isNull);
      expect(cache.list('categories'), isNotNull);
    });

    test('a feed falls back to its saved copy when the server cannot be reached', () async {
      final client = await setUpTestLocator();
      final prefs = await SharedPreferences.getInstance();
      final cache = OfflineCache(prefs, client);
      final saved = Listing(
        id: id, title: 'Casio calculator', price: 15000, currency: 'MWK', negotiable: false, type: 'product',
        imagePaths: const [], thumbPaths: const [], createdAt: DateTime(2026, 11, 1), sellerVerified: false, isFavorite: false,
      );
      await cache.put('feed', [saved.toMap()]);

      final feed = ListingFeedController((_) async => throw Exception('Failed host lookup'), cacheKey: 'feed', cache: cache);
      await feed.refresh();
      expect(feed.status, FeedStatus.ready);
      expect(feed.fromCache, isTrue);
      expect(feed.items.single.title, 'Casio calculator');
      expect(feed.hasMore, isFalse);

      final empty = ListingFeedController((_) async => throw Exception('boom'), cacheKey: 'none', cache: cache);
      await empty.refresh();
      expect(empty.status, FeedStatus.error);
    });

    test('a successful load replaces the saved copy', () async {
      final client = await setUpTestLocator();
      final prefs = await SharedPreferences.getInstance();
      final cache = OfflineCache(prefs, client);
      final fresh = Listing(
        id: id, title: 'Fresh item', price: 1, currency: 'MWK', negotiable: false, type: 'product',
        imagePaths: const [], thumbPaths: const [], createdAt: DateTime(2026, 11, 2), sellerVerified: false, isFavorite: false,
      );
      final feed = ListingFeedController((_) async => [fresh], cacheKey: 'feed2', cache: cache);
      await feed.refresh();
      expect(feed.fromCache, isFalse);
      expect(cache.list('feed2')!.single['title'], 'Fresh item');
    });
  });

  group('helpers', () {
    test('network errors are recognised so actions can wait', () {
      expect(isNetworkError(Exception('Failed host lookup: example.com')), isTrue);
      expect(isNetworkError(Exception('permission denied')), isFalse);
    });

    test('client ids are valid version 4 uuids and unique', () {
      final a = newUuid();
      final b = newUuid();
      expect(a, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
      expect(a, isNot(b));
    });

    test('words from the server list are enforced on the device', () {
      expect(Moderation.isFlagged('this is zzzbadword here'), isFalse);
      Moderation.addRemoteTerms([(term: 'zzzbadword', strict: false)]);
      expect(Moderation.isFlagged('this is zzzbadword here'), isTrue);
    });
  });
}
