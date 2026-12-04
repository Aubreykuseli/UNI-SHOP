import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/features/home/data/top_seller.dart';

void main() {
  test('parses the top_sellers row', () {
    final s = TopSeller.fromMap({
      'id': 'u1', 'name': ' Chikondi ', 'avatar_path': 'a.jpg', 'verified': true,
      'rating_avg': 4.5, 'rating_count': 8, 'listing_count': 3,
    });
    expect(s.name, 'Chikondi');
    expect(s.verified, isTrue);
    expect(s.hasRating, isTrue);
    expect(s.listingCount, 3);
  });

  test('missing values fall back safely', () {
    final s = TopSeller.fromMap({'id': 'u2', 'name': null, 'rating_avg': null, 'rating_count': 0});
    expect(s.name, 'Seller');
    expect(s.hasRating, isFalse);
    expect(s.verified, isFalse);
    expect(s.listingCount, 0);
  });
}
