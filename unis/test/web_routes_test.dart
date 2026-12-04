import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/features/chat/chat_screen.dart';
import 'package:uni_shop/features/home/data/listings_repository.dart';
import 'package:uni_shop/features/listings/listing_detail_screen.dart';
import 'package:uni_shop/features/listings/search_screen.dart';
import 'package:uni_shop/features/profile/presentation/public_profile_screen.dart';
import 'package:uni_shop/web/web_pages.dart';
import 'package:uni_shop/web/web_routes.dart';

void main() {
  const id = '11111111-2222-3333-4444-555555555555';

  group('normalize', () {
    test('drops host, trailing slash and unknown query values', () {
      expect(WebRoutes.normalize(Uri.parse('https://uni-shop.app/l/$id/?utm_source=x')), Uri(path: '/l/$id'));
      expect(WebRoutes.normalize(Uri.parse('https://uni-shop.app')), Uri(path: '/'));
    });

    test('keeps the query of search addresses', () {
      final u = WebRoutes.normalize(Uri.parse('/search?q=laptop&type=product'));
      expect(u.path, '/search');
      expect(u.queryParameters, {'q': 'laptop', 'type': 'product'});
    });

    test('reads old hash links', () {
      expect(WebRoutes.normalize(Uri.parse('https://uni-shop.app/#/p/$id')), Uri(path: '/p/$id'));
    });
  });

  group('tabs', () {
    test('map both ways', () {
      expect(WebRoutes.tabFor(Uri(path: '/')), 0);
      expect(WebRoutes.tabFor(Uri(path: '/browse')), 1);
      expect(WebRoutes.tabFor(Uri(path: '/messages')), 3);
      expect(WebRoutes.tabFor(Uri(path: '/sellers')), 4);
      expect(WebRoutes.tabFor(Uri(path: '/l/$id')), isNull);
      expect(WebRoutes.uriForTab(1), Uri(path: '/browse'));
      expect(WebRoutes.uriForTab(0), Uri(path: '/'));
    });

    test('pages that need an account', () {
      expect(WebRoutes.requiresAuth(Uri(path: '/favorites')), isTrue);
      expect(WebRoutes.requiresAuth(Uri(path: '/messages')), isTrue);
      expect(WebRoutes.requiresAuth(Uri(path: '/chat/$id')), isTrue);
      expect(WebRoutes.requiresAuth(Uri(path: '/l/$id')), isFalse);
      expect(WebRoutes.requiresAuth(Uri(path: '/about')), isFalse);
    });
  });

  group('pages', () {
    test('listing, seller and chat addresses open their screens', () {
      expect(WebRoutes.pageFor(Uri(path: '/l/$id')), isA<ListingDetailScreen>());
      expect(WebRoutes.pageFor(Uri(path: '/p/$id')), isA<PublicProfileScreen>());
      expect(WebRoutes.pageFor(Uri(path: '/chat/$id')), isA<ChatScreen>());
      expect(WebRoutes.pageFor(Uri(path: '/c/electronics')), isA<WebCategoryPage>());
      expect(WebRoutes.pageFor(Uri(path: '/about')), isA<WebInfoPage>());
    });

    test('bad ids and unknown addresses open nothing', () {
      expect(WebRoutes.pageFor(Uri(path: '/l/not-an-id')), isNull);
      expect(WebRoutes.pageFor(Uri(path: '/l')), isNull);
      expect(WebRoutes.pageFor(Uri(path: '/c/Bad Slug')), isNull);
      expect(WebRoutes.pageFor(Uri(path: '/nothing-here')), isNull);
      expect(WebRoutes.pageFor(Uri(path: '/favorites/extra')), isNull);
    });

    test('a page and its address agree', () {
      final listing = WebRoutes.pageFor(Uri(path: '/l/$id'))!;
      expect(WebRoutes.uriOfWidget(listing), Uri(path: '/l/$id'));
      final about = WebRoutes.pageFor(Uri(path: '/about'))!;
      expect(WebRoutes.uriOfWidget(about), Uri(path: '/about'));
      final terms = WebRoutes.pageFor(Uri(path: '/terms'))!;
      expect(WebRoutes.uriOfWidget(terms), Uri(path: '/terms'));
      final privacy = WebRoutes.pageFor(Uri(path: '/privacy'))!;
      expect(WebRoutes.uriOfWidget(privacy), Uri(path: '/privacy'));
    });
  });

  group('search addresses', () {
    test('filters survive a round trip', () {
      const f = ListingFilters(query: 'laptop', categoryId: id, categoryName: 'Electronics', type: 'product', sort: SortOrder.priceAsc);
      final u = WebRoutes.searchUri(f);
      expect(u.path, '/search');
      final back = WebRoutes.filtersFrom(u.queryParameters);
      expect(back.query, 'laptop');
      expect(back.categoryId, id);
      expect(back.categoryName, 'Electronics');
      expect(back.type, 'product');
      expect(back.sort, SortOrder.priceAsc);
    });

    test('plain search has no query string and unknown types are ignored', () {
      expect(WebRoutes.searchUri(const ListingFilters()), Uri(path: '/search'));
      expect(WebRoutes.filtersFrom({'type': 'weird'}).type, isNull);
    });

    test('a search page knows its address', () {
      final page = WebRoutes.pageFor(Uri.parse('/search?q=desk'))!;
      expect(page, isA<SearchScreen>());
      expect(WebRoutes.uriOfWidget(page), Uri.parse('/search?q=desk'));
    });
  });

  group('top bar active link', () {
    Uri search(ListingFilters f) => WebRoutes.searchUri(f);

    test('each link is active only for exactly what it opens', () {
      expect(WebRoutes.navKeyFor(search(const ListingFilters(type: 'product'))), 'products');
      expect(WebRoutes.navKeyFor(search(const ListingFilters(type: 'service'))), 'services');
      expect(WebRoutes.navKeyFor(search(const ListingFilters(sort: SortOrder.popular))), 'trending');
      expect(WebRoutes.navKeyFor(search(const ListingFilters())), 'new');
      expect(WebRoutes.navKeyFor(Uri(path: '/my-listings')), 'my-listings');
      expect(WebRoutes.navKeyFor(Uri(path: '/about')), 'about');
      expect(WebRoutes.navKeyFor(Uri(path: '/contact')), 'contact');
    });

    test('a search with words or a category is not one of the links', () {
      expect(WebRoutes.navKeyFor(search(const ListingFilters(query: 'desk', type: 'product'))), isNull);
      expect(WebRoutes.navKeyFor(search(const ListingFilters(categoryId: id, categoryName: 'Books'))), isNull);
      expect(WebRoutes.navKeyFor(Uri(path: '/settings')), isNull);
      expect(WebRoutes.navKeyFor(null), isNull);
    });

    test('My campus needs the signed in person\'s own university', () {
      final u = search(const ListingFilters(collegeId: id, collegeName: 'Unima'));
      expect(WebRoutes.navKeyFor(u, collegeId: id), 'campus');
      expect(WebRoutes.navKeyFor(u, collegeId: '99999999-2222-3333-4444-555555555555'), isNull);
      expect(WebRoutes.navKeyFor(u), isNull);
    });

    test('the university survives the address', () {
      final back = WebRoutes.filtersFrom(search(const ListingFilters(collegeId: id, collegeName: 'Unima')).queryParameters);
      expect(back.collegeId, id);
      expect(back.collegeName, 'Unima');
    });
  });

  test('titles', () {
    expect(WebRoutes.titleFor(Uri(path: '/')), contains('UNI-SHOP'));
    expect(WebRoutes.titleFor(Uri(path: '/browse')), 'Browse listings | UNI-SHOP');
    expect(WebRoutes.titleFor(Uri(path: '/unknown')), 'UNI-SHOP');
  });
}
