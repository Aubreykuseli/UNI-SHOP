import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show GestureBinding, PointerDeviceKind, PointerScrollEvent, PointerSignalEvent;
import 'package:flutter/scheduler.dart';

import '../core/di/service_locator.dart';
import '../core/navigation/app_navigator.dart';
import '../core/theme/tokens.dart';
import '../features/auth/presentation/auth_helpers.dart';
import '../features/auth/presentation/registration/registration_controller.dart';
import '../features/auth/presentation/registration/registration_screen.dart';
import '../features/home/data/listings_repository.dart';
import '../features/home/presentation/home_tab.dart';
import '../features/home/presentation/sellers_screen.dart';
import '../features/listings/listings_tab.dart';
import '../features/listings/search_screen.dart';
import '../features/posting/post_wizard_screen.dart';
import 'web_footer.dart';
import 'web_history.dart';
import 'web_layout.dart';
import 'web_messages_page.dart';
import 'web_routes.dart';
import 'web_sidebars.dart';
import 'web_top_nav.dart';

/// The website layout for tablets and desktops: sticky top bar, left sidebar, the page in the
/// middle (with its own navigator, so pages open without losing the bars) and a right sidebar on
/// Home and Browse. Tab numbers match the phone layout: 0 Home, 1 Browse, 2 Post, 3 Messages, 4 Sellers.
class WebShell extends StatefulWidget {
  const WebShell({super.key});

  @override
  State<WebShell> createState() => _WebShellState();
}

/// Scrolling inside the page area of the website.
///
/// Clamping physics everywhere (no rubber band, which would fight the footer reveal on Mac and iPad).
/// On normal pages there are NO scroll bars inside the page: the one bar on the right edge of the window
/// (see _edgeBar) covers the page and the footer as one scroll. Only on Messages, where the conversation list
/// and the chat scroll separately, each list keeps its own bar.
class _ContentScrollBehavior extends MaterialScrollBehavior {
  const _ContentScrollBehavior({required this.showBars});

  final bool showBars;

  @override
  Set<PointerDeviceKind> get dragDevices => {...super.dragDevices, PointerDeviceKind.mouse};

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const ClampingScrollPhysics();

  @override
  bool shouldNotify(covariant _ContentScrollBehavior oldDelegate) => oldDelegate.showBars != showBars;

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    if (!showBars) return child;
    if (details.direction != AxisDirection.down && details.direction != AxisDirection.up) return child;
    final p = context.palette;
    return ScrollbarTheme(
      data: ScrollbarThemeData(
        thickness: WidgetStateProperty.all(8),
        radius: const Radius.circular(4),
        thumbColor: WidgetStateProperty.all(p.muted.withOpacity(0.55)),
        crossAxisMargin: 2,
        minThumbLength: 48,
      ),
      child: Scrollbar(controller: details.controller, thumbVisibility: true, interactive: true, child: child),
    );
  }
}

/// Marks one tab of the page stack. Tabs that are not showing stay built (so they keep their place), and this
/// lets the shell tell them apart from the page that is on screen.
class _ActiveGate extends StatelessWidget {
  const _ActiveGate({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

class _DepthObserver extends NavigatorObserver {
  _DepthObserver(this.depth, this.routes, this.chatOpen, this.topPath, this.topUri, this.onChange);

  /// Called after every change of the page stack, once the new page is in the tree.
  final VoidCallback onChange;

  /// Number of pages (popups, menus and dialogs are not pages and are not counted).
  final ValueNotifier<int> depth;

  /// Number of routes of any kind, popups and menus included. Only the back button uses it, so Back closes an
  /// open menu first. It must not drive the layout (see [depth]).
  final ValueNotifier<int> routes;

  /// True while the page on top is a conversation (opened from anywhere, for example "Message seller").
  final ValueNotifier<bool> chatOpen;

  /// Address of the page on top (for example /about), or null when it has none or only a tab is showing.
  final ValueNotifier<String?> topPath;

  /// The same with its query (search pages differ only by it), for the active link of the top bar.
  final ValueNotifier<Uri?> topUri;
  int _count = 0;
  Route<dynamic>? _top;

  void _publish([int attempt = 0]) {
    final value = _count < 1 ? 1 : _count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (depth.value != value) depth.value = value;
      final top = _top;
      var chat = false;
      String? path;
      Uri? uri;
      if (top != null) {
        final found = WebRoutes.identify(top);
        // A page that is still being built cannot be identified yet: look again on the next frame.
        if (!found.ready && attempt < 5) return _publish(attempt + 1);
        chat = found.uri?.pathSegments.firstOrNull == 'chat';
        path = found.uri?.path;
        uri = found.uri;
      }
      if (topPath.value != path) topPath.value = path;
      if (topUri.value != uri) topUri.value = uri;
      if (chatOpen.value != chat) chatOpen.value = chat;
      onChange();
    });
  }

  int _all = 0;

  void _trackAll(int by) {
    _all += by;
    final value = _all < 1 ? 1 : _all;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (routes.value != value) routes.value = value;
    });
  }

  // Only real pages count for the layout. A popup menu (the three dots in a chat or a list), a dropdown or a
  // dialog that opens in this navigator is not a page: counting it made the shell think the person had left
  // Messages or the chat, so the whole site shifted (the window scroll bar and the footer appeared) while the
  // menu was open.
  static bool _isPage(Route<dynamic>? route) => route is PageRoute<dynamic>;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _trackAll(1);
    if (!_isPage(route)) return;
    _count++;
    _top = route;
    _publish();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _trackAll(-1);
    if (!_isPage(route)) return;
    _count--;
    _top = previousRoute;
    _publish();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _trackAll(-1);
    if (!_isPage(route)) return;
    _count--;
    if (identical(_top, route)) _top = previousRoute;
    _publish();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (!_isPage(newRoute) && !_isPage(oldRoute)) return;
    if (identical(_top, oldRoute)) _top = newRoute;
    _publish();
  }
}

class _WebShellState extends State<WebShell> {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  final ValueNotifier<int> _tab = ValueNotifier<int>(0);
  final ValueNotifier<int> _depth = ValueNotifier<int>(1);

  /// Routes of any kind, menus included. Drives only the back button.
  final ValueNotifier<int> _routes = ValueNotifier<int>(1);
  final ValueNotifier<bool> _chatOpen = ValueNotifier<bool>(false);
  final ValueNotifier<String?> _topPath = ValueNotifier<String?>(null);
  final ValueNotifier<Uri?> _topUri = ValueNotifier<Uri?>(null);
  late final _DepthObserver _observer = _DepthObserver(_depth, _routes, _chatOpen, _topPath, _topUri, _onNavChanged);
  final Set<int> _visited = {0};

  // ---- One scroll for the whole site -------------------------------------------------------------------------
  //
  // The page in the middle scrolls on its own. When it reaches its end, more scrolling slides the whole site up
  // to reveal the footer, which sits under the sidebars and the page, full width. Scrolling back up first hides
  // the footer again and only then scrolls the page. The two never move at the same time.
  //
  // _page below is the footer slide. It is never moved by the user directly (no physics, no bar): only by
  // _scrollBy, so there is exactly one place that decides who scrolls.
  final ScrollController _page = ScrollController();

  /// The right sidebar's scroll position. It has no scroll of its own on pages that scroll: it follows the page
  /// (see _syncSide), so the sidebar and the page move together.
  final ScrollController _side = ScrollController();

  /// True on Messages and open conversations: two panes that scroll on their own, no footer, no window bar.
  final ValueNotifier<bool> _pane = ValueNotifier<bool>(false);

  /// True while any of the footer is showing. The page behind must not scroll then.
  final ValueNotifier<bool> _footerOut = ValueNotifier<bool>(false);

  /// The scroll area of the page that is on screen (see _findInner). Null until found.
  ScrollableState? _inner;
  DateTime _routeChangedAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _settle;
  bool _touchPull = false;

  /// The window scroll bar: (start, size) as fractions of the track, null when nothing scrolls.
  final ValueNotifier<({double start, double size})?> _bar = ValueNotifier(null);

  int _listingsEpoch = 0;

  late final WebActions _actions = WebActions(
    select: _select,
    post: _post,
    open: _open,
    openAuthed: _openAuthed,
    search: _search,
  );

  static const _reasons = {
    3: 'Create an account to message buyers and sellers.',
  };

  bool _needsAuth(int tab) => tab == 3;

  @override
  void initState() {
    super.initState();
    AppNavigator.contentKey = _navKey;
    AppNavigator.tabRequest.addListener(_onTabRequest);
    AppNavigator.markReady();
    _tab.addListener(_reportTab);
    _tab.addListener(_onNavChanged);
    _depth.addListener(_onNavChanged);
    _chatOpen.addListener(_onNavChanged);
    session.addListener(_onNavChanged);
    _page.addListener(_onPage);
    WebHistory.instance.shellReady();
  }

  @override
  void dispose() {
    AppNavigator.tabRequest.removeListener(_onTabRequest);
    _tab.removeListener(_reportTab);
    _tab.removeListener(_onNavChanged);
    _depth.removeListener(_onNavChanged);
    _chatOpen.removeListener(_onNavChanged);
    session.removeListener(_onNavChanged);
    WebHistory.instance.shellGone(content: true);
    if (AppNavigator.contentKey == _navKey) AppNavigator.contentKey = null;
    _settle?.cancel();
    _page.removeListener(_onPage);
    _page.dispose();
    _side.dispose();
    _pane.dispose();
    _footerOut.dispose();
    _bar.dispose();
    _tab.dispose();
    _depth.dispose();
    _routes.dispose();
    _chatOpen.dispose();
    _topUri.dispose();
    super.dispose();
  }

  bool _computePane() {
    final index = (!session.signedIn && _needsAuth(_tab.value)) ? 0 : _tab.value;
    return (index == 3 && _depth.value <= 1) || _chatOpen.value;
  }

  /// A page or tab changed: forget the old scroll area, hide the footer, find the new page's scroll area.
  void _onNavChanged() {
    if (!mounted) return;
    _inner = null;
    _routeChangedAt = DateTime.now();
    final pane = _computePane();
    final enteredPane = pane && !_pane.value;
    if (_pane.value != pane) _pane.value = pane;
    _toTop();
    if (pane) {
      // Always show the sidebar from its top on Messages, whatever the previous page had scrolled it to.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_side.hasClients || !_side.position.hasPixels) return;
        if (enteredPane && _side.offset != 0) _side.jumpTo(0);
        _syncSide();
      });
    }
    // A page animates in, and both pages are on screen for a moment: look again once it has settled.
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      _inner = null;
      _recomputeBar();
    });
    _schedule(_recomputeBar);
  }

  /// The footer lives under the whole site, so after any navigation it slides away again.
  void _toTop() {
    if (_page.hasClients && _page.position.hasPixels && _page.offset > 0) _page.jumpTo(0);
  }

  void _onPage() {
    final out = _reveal > 0.5;
    if (_footerOut.value != out) _footerOut.value = out;
    _recomputeBar();
  }

  double get _footerMax => (_page.hasClients && _page.position.hasContentDimensions) ? math.max(0.0, _page.position.maxScrollExtent) : 0.0;
  double get _reveal => (_page.hasClients && _page.position.hasPixels) ? _page.offset : 0.0;

  void _setReveal(double v) {
    if (!_page.hasClients || !_page.position.hasPixels) return;
    final t = v.clamp(0.0, _footerMax);
    if ((t - _page.offset).abs() > 0.01) _page.jumpTo(t);
  }

  // ---- Finding the scroll area of the page on screen ----------------------------------------------------------

  /// False for anything that is built but not showing: tabs behind the current one, pages covered by another page.
  bool _isActive(BuildContext ctx) {
    try {
      var active = true;
      ctx.visitAncestorElements((a) {
        final w = a.widget;
        if ((w is Offstage && w.offstage) || (w is TickerMode && !w.enabled) || (w is _ActiveGate && !w.active)) {
          active = false;
          return false;
        }
        return true;
      });
      return active;
    } catch (_) {
      return false;
    }
  }

  /// The biggest vertical scroll area that is on screen in the page area, ignoring lists inside it and anything hidden.
  ScrollableState? _findInner() {
    final root = _navKey.currentContext;
    if (root is! Element) return null;
    ScrollableState? best;
    double bestView = -1;
    void walk(Element e) {
      final w = e.widget;
      if ((w is Offstage && w.offstage) || (w is TickerMode && !w.enabled) || (w is _ActiveGate && !w.active)) return;
      if (w is Scrollable && e is StatefulElement && e.state is ScrollableState) {
        final st = e.state as ScrollableState;
        final pos = st.position;
        if (pos.hasPixels && pos.hasViewportDimension && pos.axis == Axis.vertical && pos.viewportDimension >= bestView) {
          best = st;
          bestView = pos.viewportDimension;
        }
        return; // lists inside a scroll area are not the page
      }
      e.visitChildren(walk);
    }

    root.visitChildren(walk);
    return best;
  }

  ScrollableState? _innerState() {
    final settling = DateTime.now().difference(_routeChangedAt) < const Duration(milliseconds: 700);
    final c = _inner;
    if (!settling && c != null && c.mounted && _isActive(c.context)) {
      try {
        if (c.position.hasPixels) return c;
      } catch (_) {}
    }
    return _inner = _findInner();
  }

  /// The page's scroll position, or null when there is none to use.
  ScrollPosition? _innerPos() {
    final st = _innerState();
    if (st == null || !st.mounted) return null;
    final p = st.position;
    return (p.hasPixels && p.hasContentDimensions) ? p : null;
  }

  void _schedule(VoidCallback fn) {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle || phase == SchedulerPhase.postFrameCallbacks) {
      fn();
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) => fn());
    }
  }

  // ---- Input: the single place that decides who scrolls --------------------------------------------------------

  /// Positive [dy] scrolls down. Down: the page first, then the footer slides up. Up: the footer slides away
  /// first, then the page.
  void _scrollBy(double dy) {
    if (dy == 0 || _pane.value) return;
    var rest = dy;
    final pos = _innerPos();
    if (rest > 0) {
      if (pos != null) {
        final room = pos.maxScrollExtent - pos.pixels;
        if (room > 0) {
          final take = math.min(room, rest);
          pos.jumpTo(pos.pixels + take);
          rest -= take;
        }
      }
      if (rest > 0) _setReveal(_reveal + rest);
    } else {
      final r = _reveal;
      if (r > 0) {
        final take = math.min(r, -rest);
        _setReveal(r - take);
        rest += take;
      }
      if (rest < 0 && pos != null) pos.jumpTo((pos.pixels + rest).clamp(pos.minScrollExtent, pos.maxScrollExtent));
    }
  }

  /// Mouse wheel and trackpad. Runs only when nothing under the pointer scrolled by itself: the page at its end,
  /// the sidebars, the footer, the window bar. While the footer is showing, the overlay in [build] claims the
  /// wheel first so the page behind cannot scroll underneath it.
  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || _pane.value) return;
    final d = e.scrollDelta;
    if (d.dy == 0 || d.dx.abs() > d.dy.abs()) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
      if (ev is PointerScrollEvent) _scrollBy(ev.scrollDelta.dy);
    });
  }

  /// Finger or mouse drag. Dragging past the end of the page pulls the footer up.
  bool _onContentScroll(Notification n) {
    if (_pane.value) return false;
    ScrollMetrics? m;
    BuildContext? ctx;
    if (n is ScrollNotification) {
      m = n.metrics;
      ctx = n.context;
    } else if (n is ScrollMetricsNotification) {
      m = n.metrics;
      ctx = n.context;
    }
    if (m == null || m.axis != Axis.vertical) return false;
    if (n is ScrollNotification && n.depth != 0) return false;

    // A bigger scroll area than the one we know has appeared (a page finished loading): look again.
    final origin = ctx == null ? null : Scrollable.maybeOf(ctx);
    final known = _inner;
    if (origin != null && known != null && known.mounted && !identical(origin, known) && m.viewportDimension >= known.position.viewportDimension) {
      if (_isActive(origin.context)) _inner = origin;
    }

    if (n is OverscrollNotification && n.overscroll > 0 && n.dragDetails != null) {
      _touchPull = true;
      _setReveal(_reveal + n.overscroll);
    } else if (n is ScrollEndNotification && _touchPull) {
      _touchPull = false;
      _snap();
    }
    _schedule(_recomputeBar);
    return false;
  }

  /// After a drag, the footer settles fully open or fully closed instead of stopping half way.
  void _snap({double velocity = 0}) {
    if (!_page.hasClients || !_page.position.hasPixels) return;
    final max = _footerMax;
    final r = _reveal;
    if (r <= 0 || r >= max) return;
    final target = velocity < -300 ? max : (velocity > 300 ? 0.0 : (r > max / 2 ? max : 0.0));
    _page.animateTo(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
  }

  // ---- The window scroll bar: page and footer as one scroll ----------------------------------------------------

  ({double innerMax, double innerPix, double outerMax, double outerPix, double view})? _metrics() {
    if (!_page.hasClients) return null;
    final outer = _page.position;
    if (!outer.hasPixels || !outer.hasContentDimensions || !outer.hasViewportDimension) return null;
    var innerMax = 0.0;
    var innerPix = 0.0;
    final st = _innerState();
    if (st != null && st.mounted) {
      final p = st.position;
      if (p.hasPixels && p.hasContentDimensions) {
        innerMax = math.max(0.0, p.maxScrollExtent - p.minScrollExtent);
        innerPix = (p.pixels - p.minScrollExtent).clamp(0.0, innerMax);
      }
    }
    return (innerMax: innerMax, innerPix: innerPix, outerMax: outer.maxScrollExtent, outerPix: outer.pixels, view: outer.viewportDimension);
  }

  /// The right sidebar rides along with the page: it moves by the same distance as the page and the footer
  /// slide, and stops when its own content ends. On Messages the sidebar scrolls by itself (nothing else does).
  void _syncSide() {
    if (!_side.hasClients) return;
    final pos = _side.position;
    if (!pos.hasPixels || !pos.hasContentDimensions) return;
    if (_pane.value) {
      // Messages and open conversations: the sidebar scrolls on its own, so never leave it parked past its
      // content (it would look hidden) after the page before it had scrolled it down.
      final top = pos.minScrollExtent;
      final bottom = math.max(top, pos.maxScrollExtent);
      final fixed = pos.pixels.clamp(top, bottom).toDouble();
      if ((fixed - pos.pixels).abs() > 0.5) pos.jumpTo(fixed);
      return;
    }
    final m = _metrics();
    final travelled = (m?.innerPix ?? 0.0) + _reveal;
    final target = travelled.clamp(0.0, math.max(0.0, pos.maxScrollExtent)).toDouble();
    if ((target - pos.pixels).abs() > 0.5) pos.jumpTo(target);
  }

  void _recomputeBar() {
    if (!mounted) return;
    _syncSide();
    ({double start, double size})? next;
    final m = _pane.value ? null : _metrics();
    if (m != null && m.innerMax + m.outerMax >= 1) {
      final total = m.innerMax + m.outerMax + m.view;
      final size = (m.view / total).clamp(0.08, 1.0);
      final start = ((m.innerPix + m.outerPix) / total).clamp(0.0, 1.0 - size);
      next = (start: start, size: size);
    }
    if (_bar.value != next) _bar.value = next;
  }

  void _moveBarTo(double target) {
    final m = _metrics();
    if (m == null) return;
    final pos = _innerPos();
    final t = target.clamp(0.0, m.innerMax + m.outerMax);
    if (t <= m.innerMax) {
      _setReveal(0);
      if (pos != null) pos.jumpTo(pos.minScrollExtent + t);
    } else {
      if (pos != null) pos.jumpTo(pos.minScrollExtent + m.innerMax);
      _setReveal(t - m.innerMax);
    }
  }

  void _dragBar(double dy, double trackHeight) {
    final m = _metrics();
    if (m == null || trackHeight <= 0) return;
    final total = m.innerMax + m.outerMax + m.view;
    _moveBarTo(m.innerPix + m.outerPix + dy * total / trackHeight);
  }

  void _jumpBar(double dy, double trackHeight) {
    final m = _metrics();
    if (m == null || trackHeight <= 0) return;
    final total = m.innerMax + m.outerMax + m.view;
    _moveBarTo(dy / trackHeight * total - m.view / 2);
  }

  /// The one scroll bar of the site, in its own strip at the right edge of the window so it never covers content.
  Widget _edgeBar(BuildContext context) {
    final p = context.palette;
    return ValueListenableBuilder<({double start, double size})?>(
      valueListenable: _bar,
      builder: (context, bar, _) {
        if (bar == null) return const SizedBox.shrink();
        return LayoutBuilder(builder: (context, box) {
          final h = box.maxHeight;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _jumpBar(d.localPosition.dy, h),
            onVerticalDragUpdate: (d) => _dragBar(d.delta.dy, h),
            child: MouseRegion(
              cursor: SystemMouseCursors.basic,
              child: Stack(children: [
                Positioned.fill(child: ColoredBox(color: p.border.withOpacity(0.25))),
                Positioned(
                  top: bar.start * h,
                  height: bar.size * h,
                  right: 2,
                  width: 10,
                  child: DecoratedBox(decoration: BoxDecoration(color: p.muted.withOpacity(0.7), borderRadius: BorderRadius.circular(5))),
                ),
              ]),
            ),
          );
        });
      },
    );
  }

  void _reportTab() => WebHistory.instance.setTab(_tab.value);

  void _onTabRequest() {
    final r = AppNavigator.tabRequest.value;
    if (r == null || !mounted) return;
    if (r.tab == 2) return;
    if (_needsAuth(r.tab) && !session.signedIn) return;
    _tab.value = r.tab;
  }

  Future<void> _select(int i) async {
    if (_needsAuth(i) && !session.signedIn) {
      final ok = await requireAuth(context, reason: _reasons[i] ?? 'Sign in to continue.');
      if (!ok || !mounted) return;
    }
    _toTop();
    _navKey.currentState?.popUntil((r) => r.isFirst);
    _tab.value = i;
  }

  void _open(Widget page) {
    final nav = _navKey.currentState;
    if (nav == null) return;
    _toTop();
    nav.popUntil((r) => r.isFirst);
    nav.push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _openAuthed(Widget page, String reason) async {
    if (!session.signedIn) {
      final ok = await requireAuth(context, reason: reason);
      if (!ok || !mounted) return;
    }
    _open(page);
  }

  void _search(ListingFilters filters, {String? title, bool autofocus = false}) {
    _open(SearchScreen(initial: filters, title: title, autofocus: autofocus));
  }

  Future<void> _post() async {
    if (!session.signedIn) {
      final ok = await requireAuth(context, reason: 'Create an account to post products and services.');
      if (!ok || !mounted) return;
    }
    final nav = _navKey.currentState;
    if (nav == null) return;
    _toTop();
    nav.popUntil((r) => r.isFirst);
    if (!(session.profile?.isSeller ?? false)) {
      await nav.push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.sellerUpgrade)));
      return;
    }
    final posted = await nav.push<bool>(MaterialPageRoute<bool>(builder: (_) => const PostWizardScreen()));
    if (posted == true && mounted) {
      _listingsEpoch++;
      _tab.value = 1;
    }
  }

  Widget _root() {
    return ListenableBuilder(
      listenable: Listenable.merge([session, _tab]),
      builder: (context, _) {
        final index = (!session.signedIn && _needsAuth(_tab.value)) ? 0 : _tab.value;
        _visited.add(index);
        Widget lazy(int i, Widget Function() build) => _visited.contains(i) ? build() : const SizedBox.shrink();
        Widget gate(int i, Widget child) => _ActiveGate(active: index == i, child: child);
        return IndexedStack(
          index: index,
          children: [
            gate(0, HomeTab(active: index == 0)),
            gate(1, lazy(1, () => ListingsTab(key: ValueKey(_listingsEpoch)))),
            const SizedBox.shrink(),
            gate(3, session.signedIn ? lazy(3, () => const WebMessagesPage()) : const SizedBox.shrink()),
            gate(4, lazy(4, () => const SellersScreen())),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(builder: (context, box) {
      final tier = box.maxWidth >= WebBreakpoints.desktop ? WebTier.desktop : WebTier.tablet;
      final desktop = tier == WebTier.desktop;

      final content = ValueListenableBuilder<int>(
        valueListenable: _routes,
        builder: (context, depth, child) => NavigatorPopHandler(
          enabled: depth > 1,
          onPop: () => _navKey.currentState?.maybePop(),
          child: child!,
        ),
        child: NotificationListener<Notification>(
          onNotification: _onContentScroll,
          child: ValueListenableBuilder<bool>(
            valueListenable: _pane,
            builder: (context, pane, _) => ScrollConfiguration(
              behavior: _ContentScrollBehavior(showBars: pane),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Navigator(
                    key: _navKey,
                    observers: [_observer, WebHistory.instance.contentObserver],
                    onGenerateRoute: (settings) => MaterialPageRoute<void>(settings: settings, builder: (_) => _root()),
                  ),
                  // While the footer is showing, this transparent layer takes the wheel and drags first, so the
                  // page behind it cannot scroll at the same time. Taps and hovers pass straight through it.
                  ValueListenableBuilder<bool>(
                    valueListenable: _footerOut,
                    builder: (context, out, _) {
                      if (!out) return const SizedBox.shrink();
                      return Positioned.fill(
                        child: Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerSignal: _onSignal,
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onVerticalDragUpdate: (d) => _scrollBy(-d.delta.dy),
                            onVerticalDragEnd: (d) => _snap(velocity: d.primaryVelocity ?? 0),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final shell = ValueListenableBuilder<bool>(
        valueListenable: _pane,
        builder: (context, pane, _) => LayoutBuilder(builder: (context, area) {
          // The footer's height and the window's size decide how long the whole scroll is: measure after layout.
          WidgetsBinding.instance.addPostFrameCallback((_) => _recomputeBar());
          // The sidebars stay in place under the top bar and never move or get covered. The footer belongs to the
          // page in the middle: scrolling past the end of the page slides it up inside that column only. On Messages
          // (two separate panes) there is no footer.
          final middle = ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: SingleChildScrollView(
              controller: _page,
              primary: false,
              // Never moved by the user directly: _scrollBy decides, so the page and the footer cannot both scroll.
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: area.maxHeight, child: content),
                  if (!pane) WebFooter(onNavigate: _toTop),
                ],
              ),
            ),
          );
          final site = Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: WebBreakpoints.maxShellWidth),
              child: SizedBox(
                height: area.maxHeight,
                child: Row(
                  children: [
                    WebLeftSidebar(collapsed: !desktop, tab: _tab, actions: _actions),
                    VerticalDivider(width: 1, color: p.border),
                    Expanded(child: middle),
                    // The right sidebar is on every page on desktop, Messages and open conversations included,
                    // so it never appears or disappears as the person moves around. Only the footer and the
                    // window scroll bar depend on `pane`.
                    // Sign in, sign up and onboarding open above the whole shell, so they never show it.
                    if (desktop)
                      Row(children: [
                        // When the sidebar's content changes height (top sellers loading in, a card appearing), line it up
                        // with the page again straight away instead of waiting for the next scroll.
                        NotificationListener<ScrollMetricsNotification>(
                          onNotification: (n) {
                            if (n.depth == 0 && n.metrics.axis == Axis.vertical) _schedule(_syncSide);
                            return false;
                          },
                          child: WebRightSidebar(actions: _actions, controller: _side, selfScroll: pane),
                        ),
                      ]),
                  ],
                ),
              ),
            ),
          );
          return Listener(
            onPointerSignal: _onSignal,
            child: Row(
              children: [
                Expanded(child: site),
                if (!pane) SizedBox(width: 14, child: _edgeBar(context)),
              ],
            ),
          );
        }),
      );

      return WebEmbed(
        tier: tier,
        child: Scaffold(
          backgroundColor: p.bg,
          body: Column(
            children: [
              WebTopNav(tier: tier, tab: _tab, uri: _topUri, actions: _actions),
              Expanded(child: shell),
            ],
          ),
        ),
      );
    });
  }
}
