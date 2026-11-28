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
    final nav = key.currentState;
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
