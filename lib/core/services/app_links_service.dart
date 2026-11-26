import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../config/app_config.dart';
import '../navigation/app_navigator.dart';

/// Opens shared links inside the app:
///   https://<your domain>/l/<listing id>      com.mtechsystems.unishop://listing/<id>
///   https://<your domain>/p/<profile id>      com.mtechsystems.unishop://profile/<id>
class AppLinksService {
  static final RegExp _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);
  static StreamSubscription<Uri>? _sub;

  static Future<void> init() async {
    if (kIsWeb) {
      // On the web the link is the page address the visitor opened (path or hash route).
      final u = Uri.base;
      final d = parse(u) ?? (u.fragment.startsWith('/') ? parse(u.replace(path: u.fragment, fragment: '')) : null);
      if (d != null) AppNavigator.openOrQueue(d);
      return;
    }
    final links = AppLinks();
    _sub = links.uriLinkStream.listen((u) {
      final d = parse(u);
      if (d != null) AppNavigator.openOrQueue(d);
    }, onError: (_) {});
    try {
      final initial = await links.getInitialLink();
      final d = initial == null ? null : parse(initial);
      if (d != null) AppNavigator.openOrQueue(d);
    } catch (_) {/* no launch link */}
  }

  static void dispose() => _sub?.cancel();

  /// Turns a link into a navigation payload, or null if it is not one of ours.
  static Map<String, dynamic>? parse(Uri uri) {
    String? kind;
    String? id;
    if (uri.scheme == AppConfig.appScheme) {
      kind = uri.host;
      id = uri.pathSegments.isEmpty ? null : uri.pathSegments.first;
    } else if ((uri.scheme == 'https' || uri.scheme == 'http') && uri.host == AppConfig.shareHost && uri.pathSegments.length >= 2) {
      kind = switch (uri.pathSegments[0]) { 'l' => 'listing', 'p' => 'profile', _ => null };
      id = uri.pathSegments[1];
    }
    if (kind == null || id == null || !_uuid.hasMatch(id)) return null;
    return switch (kind) {
      'listing' => {'route': 'listing', 'listing_id': id},
      'profile' => {'route': 'profile', 'user_id': id},
      _ => null,
    };
  }
}
