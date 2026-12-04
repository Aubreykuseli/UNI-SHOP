import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/di/service_locator.dart';
import '../core/navigation/app_navigator.dart';
import 'app_router.dart';
import 'web_routes.dart';

/// Keeps the browser address bar and history in step with the pages on screen, and the other way
/// round: the back and forward buttons and typed addresses open the matching page.
///
/// It watches the navigators (the app's root one and the shell's content one), works out which
/// address the topmost page has (see [WebRoutes.identify]) and reports it to the router. Nothing
/// here runs outside the web build.
class WebHistory {
  WebHistory._();

  static final WebHistory instance = WebHistory._();

  AppRouterDelegate? delegate;

  final _Stack _root = _Stack();
  final _Stack _content = _Stack();

  int _shells = 0;
  Uri? _pending;
  Uri _reported = Uri(path: '/');
  int _tab = 0;
  bool _scheduled = false;
  int _retries = 0;

  NavigatorObserver get rootObserver => _root.observer;
  NavigatorObserver get contentObserver => _content.observer;

  bool get _ready => _shells > 0;

  /// A shell (the website layout or the phone layout) is on screen and can show pages.
  void shellReady() {
    if (!kIsWeb) return;
    _shells++;
    final pending = _pending;
    _pending = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (pending != null) {
        apply(pending);
      } else {
        _schedule();
      }
    });
  }

  void shellGone({bool content = false}) {
    if (!kIsWeb) return;
    if (_shells > 0) _shells--;
    if (content) _content.prune();
  }

  /// The visible main tab changed (0 Home, 1 Browse, 3 Messages, 4 Sellers).
  void setTab(int tab) {
    if (!kIsWeb) return;
    _tab = tab;
    _schedule();
  }

  /// Opens the page for an address that came from the browser (back, forward, typed or a link).
  void apply(Uri raw) {
    if (!kIsWeb) return;
    final uri = WebRoutes.normalize(raw);
    if (!_ready) {
      _pending = uri;
      return;
    }
    if (uri == _reported) return;
    _reported = uri;

    final tab = WebRoutes.tabFor(uri);
    if (tab != null) {
      _showTab(tab);
    } else {
      final needsAccount = WebRoutes.requiresAuth(uri) && !session.signedIn;
      final page = needsAccount ? null : WebRoutes.pageFor(uri);
      if (page == null) {
        _showTab(0);
      } else {
        _showPage(uri, page);
      }
    }
    _setTitle(uri);
    _schedule();
  }

  void _showTab(int tab) {
    final t = (tab == 3 && !session.signedIn) ? 0 : tab;
    _tab = t;
    AppNavigator.goToTab(t);
  }

  void _showPage(Uri uri, Widget page) {
    final nav = AppNavigator.activeNav;
    if (nav == null) return;
    final stack = identical(nav, AppNavigator.contentNav) ? _content : _root;
    var found = false;
    nav.popUntil((r) {
      if (r.isFirst) return true;
      if (stack.ids[r] == uri) {
        found = true;
        return true;
      }
      return false;
    });
    if (!found) {
      nav.push(MaterialPageRoute<void>(settings: RouteSettings(name: uri.toString()), builder: (_) => page));
    }
  }

  void _schedule() {
    if (!kIsWeb || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _recompute());
  }

  void _recompute() {
    _scheduled = false;
    if (!_ready) return;
    _content.prune();
    _root.prune();
    var waiting = false;
    Uri? top;
    for (final stack in [_content, _root]) {
      for (var i = stack.routes.length - 1; i >= 1; i--) {
        final r = stack.routes[i];
        if (!stack.ids.containsKey(r)) {
          final res = WebRoutes.identify(r);
          if (res.ready) {
            stack.ids[r] = res.uri;
          } else {
            waiting = true;
          }
        }
        final id = stack.ids[r];
        if (id != null) {
          top = id;
          break;
        }
      }
      if (top != null) break;
    }
    // A page that is still being built has no address yet: wait a frame instead of announcing a wrong one.
    if (waiting && _retries < 6) {
      _retries++;
      _schedule();
      return;
    }
    _retries = 0;
    _publish(top ?? WebRoutes.uriForTab(_tab));
  }

  void _publish(Uri uri) {
    if (uri == _reported) return;
    _reported = uri;
    _setTitle(uri);
    delegate?.report(uri);
  }

  void _setTitle(Uri uri) {
    SystemChrome.setApplicationSwitcherDescription(
      ApplicationSwitcherDescription(label: WebRoutes.titleFor(uri), primaryColor: 0xFF1E3550),
    );
  }
}

class _Stack {
  final List<Route<dynamic>> routes = [];
  final Map<Route<dynamic>, Uri?> ids = {};
  late final NavigatorObserver observer = _StackObserver(this);

  /// Forgets pages whose navigator is gone (for example when the layout switches between phone and website).
  void prune() {
    routes.removeWhere((r) {
      final gone = r.navigator == null;
      if (gone) ids.remove(r);
      return gone;
    });
  }
}

class _StackObserver extends NavigatorObserver {
  _StackObserver(this._stack);

  final _Stack _stack;

  void _changed() => WebHistory.instance._schedule();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.routes.add(route);
    _changed();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.routes.remove(route);
    _stack.ids.remove(route);
    _changed();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.routes.remove(route);
    _stack.ids.remove(route);
    _changed();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : _stack.routes.indexOf(oldRoute);
    if (oldRoute != null) _stack.ids.remove(oldRoute);
    if (newRoute != null) {
      if (i >= 0) {
        _stack.routes[i] = newRoute;
      } else {
        _stack.routes.add(newRoute);
      }
    }
    _changed();
  }
}
