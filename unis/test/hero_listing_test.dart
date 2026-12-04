import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/features/home/data/hero_listing.dart';
import 'package:uni_shop/features/home/data/listings_repository.dart';

HeroListing hero(String id, String type, {bool photo = true}) => HeroListing(
      listing: Listing(
        id: id,
        title: 'Item $id',
        price: 1000,
        currency: 'MWK',
        negotiable: false,
        type: type,
        imagePaths: photo ? ['$id/full.jpg'] : const [],
        thumbPaths: photo ? ['$id/thumb.jpg'] : const [],
        createdAt: DateTime(2026, 11, 20),
        sellerVerified: false,
        isFavorite: false,
      ),
    );

List<String> ids(List<HeroListing> l) => l.map((e) => e.listing.id).toList();

void main() {
  test('returns everything when there are five or fewer with photos', () {
    final r = pickHeroMix([hero('a', 'product'), hero('b', 'service'), hero('c', 'product')]);
    expect(ids(r), ['a', 'b', 'c']);
  });

  test('skips listings without a photo', () {
    final r = pickHeroMix([hero('a', 'product', photo: false), hero('b', 'service')]);
    expect(ids(r), ['b']);
  });

  test('keeps popular order and picks five', () {
    final ranked = [for (var i = 0; i < 8; i++) hero('p$i', i.isEven ? 'product' : 'service')];
    final r = pickHeroMix(ranked);
    expect(r.length, 5);
    expect(ids(r), ['p0', 'p1', 'p2', 'p3', 'p4']);
  });

  test('pulls services in when products dominate the ranking', () {
    final ranked = [
      for (var i = 0; i < 7; i++) hero('p$i', 'product'),
      hero('s0', 'service'),
      hero('s1', 'service'),
    ];
    final r = pickHeroMix(ranked);
    expect(r.length, 5);
    expect(r.where((h) => h.listing.type == 'service').length, 2);
    expect(r.where((h) => h.listing.type == 'product').length, 3);
    expect(ids(r), ['p0', 'p1', 'p2', 's0', 's1']);
  });

  test('uses what exists when only one service is available', () {
    final ranked = [for (var i = 0; i < 7; i++) hero('p$i', 'product'), hero('s0', 'service')];
    final r = pickHeroMix(ranked);
    expect(r.length, 5);
    expect(r.where((h) => h.listing.type == 'service').length, 1);
  });

  test('map round trip keeps seller and campus', () {
    final h = HeroListing(listing: hero('a', 'service').listing, sellerName: 'Chikondi Banda', campus: 'Main campus');
    final back = HeroListing.fromMap(h.toMap());
    expect(back.sellerName, 'Chikondi Banda');
    expect(back.campus, 'Main campus');
    expect(back.listing.type, 'service');
  });

  test('blank seller and campus become null', () {
    final m = hero('a', 'product').toMap()..['seller_name'] = '  '..['campus'] = '';
    final back = HeroListing.fromMap(m);
    expect(back.sellerName, isNull);
    expect(back.campus, isNull);
  });
}
