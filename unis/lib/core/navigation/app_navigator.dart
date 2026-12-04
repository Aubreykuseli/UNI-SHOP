import 'package:flutter/material.dart';

import '../../features/billing/billing_screen.dart';
import '../../features/chat/chat_screen.dart';
import '../../features/listings/listing_detail_screen.dart';
import '../../features/account/account_standing_screen.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/profile/presentation/public_profile_screen.dart';
import '../../features/profile/presentation/verification_screen.dart';

/// Opens the right screen for a notification or push payload.
/// Payload keys: route (conversation | listing | billing | verification | notifications) and ids.
abstract final class AppNavigator {
  static final GlobalKey<NavigatorState> key = GlobalKey<NavigatorState>();
  static final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();

  /// Tab positions in the home shell.
  static const int tabHome = 0;
  static const int tabBrowse = 1;
  static const int tabMessages = 3;
  static const int tabSellers = 4;

  /// The home shell listens to this and switches tab. Each request is a new object so asking for
  /// the same tab twice still fires.
  static final ValueNotifier<TabRequest?> tabRequest = ValueNotifier<TabRequest?>(null);

  /// Web desktop: the navigator inside the shell's content area. Pages opened from links, alerts and
  /// buttons go here so the top bar and sidebars stay on screen. Null on phones.
  static GlobalKey<NavigatorState>? contentKey;
  static NavigatorState? get contentNav => contentKey?.currentState;

  /// The navigator new pages should be pushed on: the content area when there is one, else the root.
  static NavigatorState? get activeNav => contentNav ?? key.currentState;

  /// Closes every page on top of the shell and shows the given tab.
  static void goToTab(int tab) {
    key.currentState?.popUntil((r) => r.isFirst);
    contentNav?.popUntil((r) => r.isFirst);
    tabRequest.value = TabRequest(tab);
  }

  /// Fires each time the Browse tab should put the cursor in its search field.
  static final ValueNotifier<int> browseSearchFocus = ValueNotifier<int>(0);

  /// Set when focus was asked for before the Browse tab existed (it is built the first time it is opened).
  static bool browseSearchPending = false;

  /// Shows the Browse tab and focuses its search field.
  static void openBrowseSearch() {
    browseSearchPending = true;
    goToTab(tabBrowse);
    browseSearchFocus.value++;
  }

  static bool _ready = false;
  static Map<String, dynamic>? _pending;

  /// Opens now if the app shell is showing, otherwise holds the link until it is.
  static void openOrQueue(Map<String, dynamic> data) {
    if (_ready && key.currentState != null) {
      open(data);
    } else {
      _pending = data;
    }
  }

  /// Called once the home shell is on screen (after splash and sign in).
  static void markReady() {
    _ready = true;
    final p = _pending;
    _pending = null;
    if (p != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => open(p));
    }
  }

  static void open(Map<String, dynamic> data) {
    final nav = activeNav;
    if (nav == null) return;
    final route = data['route']?.toString();
    Widget? page;
    switch (route) {
      case 'conversation':
        final id = data['conversation_id']?.toString();
        if (id != null) page = ChatScreen(conversationId: id);
      case 'listing':
        final id = data['listing_id']?.toString();
        if (id != null) page = ListingDetailScreen(listingId: id);
      case 'profile':
        final id = data['user_id']?.toString();
        if (id != null) page = PublicProfileScreen(userId: id);
      case 'billing':
        page = const BillingScreen();
      case 'verification':
        page = const VerificationScreen();
      case 'notifications':
        page = const NotificationsScreen();
      case 'standing':
        page = const AccountStandingScreen();
    }
    if (page != null) nav.push(MaterialPageRoute<void>(builder: (_) => page!));
  }
}

/// One request to show a tab of the home shell.
class TabRequest {
  const TabRequest(this.tab);
  final int tab;
}
