import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/features/home/data/listings_repository.dart';

void main() {
  test('no filters means empty', () {
    expect(const ListingFilters().isEmpty, isTrue);
    expect(const ListingFilters().activeCount, 0);
  });

  test('counts each active filter but not the text query', () {
    final f = const ListingFilters(query: 'laptop')
        .copyWith(categoryId: 'c1', minPrice: 1000, verifiedOnly: true, sort: SortOrder.priceAsc);
    expect(f.activeCount, 4);
    expect(f.isEmpty, isFalse);
  });

  test('copyWith can clear a value by passing null and keeps others when omitted', () {
    final f = const ListingFilters().copyWith(collegeId: 'u1', campusId: 'm1');
    final cleared = f.copyWith(campusId: null);
    expect(cleared.campusId, isNull);
    expect(cleared.collegeId, 'u1');
    expect(f.copyWith(type: 'service').collegeId, 'u1');
  });

  test('listing card parses the database type', () {
    final l = Listing.fromMap({
      'id': 'a', 'title': 'Desk', 'price': 25000, 'currency': 'MWK', 'negotiable': true, 'type': 'product',
      'image_paths': ['u/a/1.jpg'], 'thumb_paths': ['u/a/t1.jpg'], 'created_at': '2026-11-20T10:00:00+00:00',
      'seller_verified': true, 'is_favorite': false, 'distance_km': 1.5, 'sort_key': -1.0,
    });
    expect(l.title, 'Desk');
    expect(l.sellerVerified, isTrue);
    expect(l.thumbPaths.single, 'u/a/t1.jpg');
    expect(l.distanceKm, 1.5);
  });

  test('premium filters count and clear', () {
    final f = const ListingFilters().copyWith(negotiableOnly: true, postedWithinDays: 7);
    expect(f.activeCount, 2);
    expect(f.copyWith(postedWithinDays: null).activeCount, 1);
    expect(f.copyWith(type: 'service').postedWithinDays, 7);
  });
}
