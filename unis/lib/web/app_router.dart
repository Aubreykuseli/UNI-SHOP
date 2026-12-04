import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';

import '../core/navigation/app_navigator.dart';
import 'web_history.dart';
import 'web_routes.dart';

/// Turns the browser address into an [Uri] the app understands, and back.
class AppRouteParser extends RouteInformationParser<Uri> {
  const AppRouteParser();

  @override
  Future<Uri> parseRouteInformation(RouteInformation routeInformation) =>
      SynchronousFuture<Uri>(WebRoutes.normalize(routeInformation.uri));

  @override
  RouteInformation? restoreRouteInformation(Uri configuration) => RouteInformation(uri: configuration);
}

/// Hosts the app's root navigator inside the Router, so the browser's address bar and the back and
/// forward buttons work. On phones and desktops (not the web) it behaves like a plain navigator.
class AppRouterDelegate extends RouterDelegate<Uri> with ChangeNotifier, PopNavigatorRouterDelegateMixin<Uri> {
  AppRouterDelegate({required this.home}) {
    WebHistory.instance.delegate = this;
  }

  final WidgetBuilder home;

  Uri _current = Uri(path: '/');

  @override
  GlobalKey<NavigatorState> get navigatorKey => AppNavigator.key;

  @override
  Uri get currentConfiguration => _current;

  /// The app moved to a new page: tell the browser.
  void report(Uri uri) {
    if (uri == _current) return;
    _current = uri;
    notifyListeners();
  }

  @override
  Future<void> setNewRoutePath(Uri configuration) {
    _current = configuration;
    WebHistory.instance.apply(configuration);
    return SynchronousFuture<void>(null);
  }

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: navigatorKey,
      observers: [WebHistory.instance.rootObserver],
      onGenerateRoute: (settings) => MaterialPageRoute<void>(settings: settings, builder: home),
    );
  }

  @override
  void dispose() {
    if (WebHistory.instance.delegate == this) WebHistory.instance.delegate = null;
    super.dispose();
  }
}
