import 'package:flutter/material.dart';

import '../core/di/service_locator.dart';
import '../core/ui/app_scaffold.dart';
import '../core/ui/icons.dart';
import '../core/ui/state_message.dart';
import '../features/auth/data/catalog_repository.dart';
import '../features/auth/data/models.dart';
import '../features/billing/billing_screen.dart';
import '../features/chat/chat_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/home/data/listings_repository.dart';
import '../features/listings/favorites_screen.dart';
import '../features/listings/listing_detail_screen.dart';
import '../features/listings/search_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/posting/my_listings_screen.dart';
import '../features/profile/presentation/public_profile_screen.dart';
import '../features/settings/legal_screen.dart';
import '../features/settings/settings_screen.dart';
import 'web_download_page.dart';
import 'web_pages.dart';
import '../core/ui/app_spinner.dart';

/// The addresses of the website and the pages they open.
///
///   /               Home            /browse     Browse          /sellers    Sellers      /messages   Messages
///   /l/ID           a listing       /p/ID       a seller        /c/SLUG     a category   /search?... search results
///   /favorites /notifications /my-listings /dashboard /settings /billing /chat/ID   (need an account)
///   /about /help /safety /contact /terms /privacy                                      (information)
abstract final class WebRoutes {
  static final RegExp _id = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
  static final RegExp _slug = RegExp(r'^[a-z0-9][a-z0-9-]{0,80}$');

  /// Strips host, trailing slash and unknown query values; reads old `/#/l/ID` links.
  static Uri normalize(Uri raw) {
    var u = raw;
    if ((u.path.isEmpty || u.path == '/') && u.fragment.startsWith('/')) {
      u = Uri.parse(u.fragment);
    }
    var path = u.path.isEmpty ? '/' : u.path;
    if (path.length > 1 && path.endsWith('/')) path = path.substring(0, path.length - 1);
    final keepQuery = path == '/search' && u.queryParameters.isNotEmpty;
    return Uri(path: path, queryParameters: keepQuery ? u.queryParameters : null);
  }

  static int? tabFor(Uri u) => switch (u.path) {
        '/' => 0,
        '/browse' => 1,
        '/messages' => 3,
        '/sellers' => 4,
        _ => null,
      };

  static Uri uriForTab(int tab) => Uri(
        path: switch (tab) {
          1 => '/browse',
          3 => '/messages',
          4 => '/sellers',
          _ => '/',
        },
      );

  static const _authPaths = {'/favorites', '/notifications', '/my-listings', '/dashboard', '/settings', '/billing'};

  static bool requiresAuth(Uri u) => u.path == '/messages' || _authPaths.contains(u.path) || (u.pathSegments.isNotEmpty && u.pathSegments.first == 'chat');

  static Uri searchUri(ListingFilters f) {
    final q = <String, String>{
      if (f.query.trim().isNotEmpty) 'q': f.query.trim(),
      if (f.categoryId != null) 'category': f.categoryId!,
      if (f.categoryName != null) 'cn': f.categoryName!,
      if (f.type != null) 'type': f.type!,
      if (f.collegeId != null) 'college': f.collegeId!,
      if (f.collegeName != null) 'col': f.collegeName!,
      if (f.sort != SortOrder.newest) 'sort': f.sort.wire,
    };
    return Uri(path: '/search', queryParameters: q.isEmpty ? null : q);
  }

  static ListingFilters filtersFrom(Map<String, String> q) {
    var sort = SortOrder.newest;
    for (final s in SortOrder.values) {
      if (s.wire == q['sort']) sort = s;
    }
    final type = q['type'];
    final college = q['college'];
    final collegeOk = college != null && _id.hasMatch(college);
    return ListingFilters(
      query: q['q'] ?? '',
      categoryId: q['category'],
      categoryName: q['cn'],
      collegeId: collegeOk ? college : null,
      collegeName: collegeOk ? q['col'] : null,
      type: (type == 'product' || type == 'service') ? type : null,
      sort: sort,
    );
  }

  /// Which link of the top bar a page belongs to, or null when it belongs to none of them (then the tab under
  /// it stays selected). Search pages count only when they are exactly what the link opens: no words typed,
  /// no category. [collegeId] is the signed in person's university, for My campus.
  static String? navKeyFor(Uri? u, {String? collegeId}) {
    if (u == null) return null;
    switch (u.path) {
      case '/about':
        return 'about';
      case '/contact':
        return 'contact';
      case '/my-listings':
        return 'my-listings';
      case '/search':
        final f = filtersFrom(u.queryParameters);
        if (f.query.isNotEmpty || f.categoryId != null || f.categoryName != null) return null;
        if (f.collegeId != null) {
          return (f.collegeId == collegeId && f.type == null && f.sort == SortOrder.newest) ? 'campus' : null;
        }
        if (f.type == 'product' && f.sort == SortOrder.newest) return 'products';
        if (f.type == 'service' && f.sort == SortOrder.newest) return 'services';
        if (f.type == null && f.sort == SortOrder.popular) return 'trending';
        if (f.type == null && f.sort == SortOrder.newest) return 'new';
        return null;
    }
    return null;
  }

  /// The page for an address, or null when the address is not a page (or is not known).
  static Widget? pageFor(Uri u) {
    final seg = u.pathSegments;
    if (seg.isEmpty) return null;
    final second = seg.length == 2 ? seg[1] : null;
    switch (seg.first) {
      case 'l':
        return (second != null && _id.hasMatch(second)) ? ListingDetailScreen(listingId: second) : null;
      case 'p':
        return (second != null && _id.hasMatch(second)) ? PublicProfileScreen(userId: second) : null;
      case 'chat':
        return (second != null && _id.hasMatch(second)) ? ChatScreen(conversationId: second) : null;
      case 'c':
        return (second != null && _slug.hasMatch(second)) ? WebCategoryPage(slug: second) : null;
      case 'search':
        final f = filtersFrom(u.queryParameters);
        return SearchScreen(initial: f, title: f.categoryName, autofocus: false);
    }
    if (seg.length != 1) return null;
    return switch (seg.first) {
      'favorites' => const FavoritesScreen(),
      'notifications' => const NotificationsScreen(),
      'my-listings' => const MyListingsScreen(),
      'dashboard' => const DashboardScreen(),
      'settings' => const SettingsScreen(),
      'billing' => const BillingScreen(),
      'about' => const WebInfoPage.about(),
      'help' => const WebInfoPage.help(),
      'safety' => const WebInfoPage.safety(),
      'contact' => const WebInfoPage.contact(),
      'download' => const WebDownloadPage(),
      'terms' => const LegalDocScreen(title: 'Terms of Service', sections: termsSections),
      'privacy' => const LegalDocScreen(title: 'Privacy Policy', sections: privacySections),
      _ => null,
    };
  }

  /// The address a page widget belongs to, or null if it has none.
  static Uri? uriOfWidget(Widget w) {
    if (w is ListingDetailScreen) return Uri(path: '/l/${w.listingId}');
    if (w is PublicProfileScreen) return Uri(path: '/p/${w.userId}');
    if (w is ChatScreen) return Uri(path: '/chat/${w.conversationId}');
    if (w is SearchScreen) return searchUri(w.initial);
    if (w is FavoritesScreen) return Uri(path: '/favorites');
    if (w is NotificationsScreen) return Uri(path: '/notifications');
    if (w is MyListingsScreen) return Uri(path: '/my-listings');
    if (w is DashboardScreen) return Uri(path: '/dashboard');
    if (w is SettingsScreen) return Uri(path: '/settings');
    if (w is BillingScreen) return Uri(path: '/billing');
    if (w is WebInfoPage) return Uri(path: w.path);
    if (w is WebDownloadPage) return Uri(path: WebDownloadPage.path);
    if (w is LegalDocScreen) return Uri(path: w.title == 'Terms of Service' ? '/terms' : '/privacy');
    return null;
  }

  /// Finds out which address a pushed page has. [ready] is false while the page is still being built.
  static ({bool ready, Uri? uri}) identify(Route<dynamic> route) {
    final name = route.settings.name;
    if (name != null && name.startsWith('/') && name != '/') {
      return (ready: true, uri: normalize(Uri.parse(name)));
    }
    if (route is! PageRoute<dynamic>) return (ready: true, uri: null);
    final context = route.subtreeContext;
    if (context is! Element) return (ready: false, uri: null);
    Uri? found;
    var budget = 700;
    void walk(Element e) {
      if (found != null || budget-- <= 0) return;
      final u = uriOfWidget(e.widget);
      if (u != null) {
        found = u;
        return;
      }
      e.visitChildren(walk);
    }

    context.visitChildren(walk);
    return (ready: true, uri: found);
  }

  /// Text for the browser tab.
  static String titleFor(Uri u) {
    if (u.path == '/') return 'UNI-SHOP | Student marketplace for Malawi';
    final seg = u.pathSegments;
    final label = switch (seg.isEmpty ? '' : seg.first) {
      'browse' => 'Browse listings',
      'sellers' => 'Sellers',
      'messages' || 'chat' => 'Messages',
      'l' => 'Listing',
      'p' => 'Seller',
      'c' => 'Category',
      'search' => 'Search',
      'favorites' => 'Saved listings',
      'notifications' => 'Alerts',
      'my-listings' => 'My listings',
      'dashboard' => 'Seller dashboard',
      'settings' => 'Settings',
      'billing' => 'Billing',
      'about' => 'About us',
      'help' => 'Help and FAQ',
      'safety' => 'Safety guidelines',
      'contact' => 'Contact us',
      'download' => 'Download the Android app',
      'terms' => 'Terms of Service',
      'privacy' => 'Privacy Policy',
      _ => '',
    };
    return label.isEmpty ? 'UNI-SHOP' : '$label | UNI-SHOP';
  }
}

/// Opens a category from its address (/c/SLUG): finds the category, then shows its listings.
class WebCategoryPage extends StatefulWidget {
  const WebCategoryPage({super.key, required this.slug});

  final String slug;

  @override
  State<WebCategoryPage> createState() => _WebCategoryPageState();
}

class _WebCategoryPageState extends State<WebCategoryPage> {
  late final Future<List<Category>> _categories = locator<CatalogRepository>().categories();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Category>>(
      future: _categories,
      builder: (context, snap) {
        if (snap.hasError) {
          return AppScaffold(
            appBar: AppBar(),
            body: StateMessage(icon: AppIcons.wifiOff, title: 'We could not load this category', message: 'Check your connection and try again.'),
          );
        }
        final cats = snap.data;
        if (cats == null) return const AppScaffold(body: Center(child: AppSpinner()));
        final match = cats.where((c) => c.slug == widget.slug);
        if (match.isEmpty) {
          return AppScaffold(
            appBar: AppBar(),
            body: const StateMessage(icon: AppIcons.search, title: 'Category not found', message: 'It may have been renamed. Browse all listings instead.'),
          );
        }
        final c = match.first;
        return SearchScreen(
          initial: const ListingFilters().copyWith(categoryId: c.id, categoryName: c.name),
          title: c.name,
          autofocus: false,
        );
      },
    );
  }
}
