import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/navigation/app_navigator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/bottom_nav.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../auth/presentation/auth_helpers.dart';
import '../../auth/presentation/registration/registration_controller.dart';
import '../../auth/presentation/registration/registration_screen.dart';
import 'categories_tab.dart';
import 'home_tab.dart';
import '../../chat/conversations_screen.dart';
import '../../notifications/badge_controller.dart';
import '../../posting/my_listings_screen.dart';
import '../../posting/post_wizard_screen.dart';

/// Bottom navigation on phones, a rail on tablets and landscape.
/// Guests can browse Home and Categories; the rest asks them to sign in.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  bool _offline = false;
  StreamSubscription<List<ConnectivityResult>>? _sub;

  static const _postIndex = 2;
  static const _listingsIndex = 3;

  // (icon, label, needs an account)
  static const _items = [
    (AppIcons.home, 'Home', false),
    (AppIcons.grid, 'Categories', false),
    (AppIcons.plus, 'Post', true),
    (AppIcons.store, 'Listings', false),
    (AppIcons.message, 'Messages', true),
  ];

  static const _reasons = {
    2: 'Create an account to post products and services.',
    4: 'Create an account to message buyers and sellers.',
  };

  int _listingsEpoch = 0;

  @override
  void initState() {
    super.initState();
    AppNavigator.markReady();
    Connectivity().checkConnectivity().then(_setConnectivity);
    _sub = Connectivity().onConnectivityChanged.listen(_setConnectivity);
  }

  void _setConnectivity(List<ConnectivityResult> r) {
    final off = r.isEmpty || r.every((e) => e == ConnectivityResult.none);
    if (mounted && off != _offline) setState(() => _offline = off);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Widget _badged(int i, Widget icon, AppPalette p) {
    if (i != 4) return icon;
    return ListenableBuilder(
      listenable: locator<BadgeController>(),
      builder: (_, __) {
        final n = locator<BadgeController>().unreadMessages;
        return Badge(
          isLabelVisible: n > 0,
          label: Text(n > 99 ? '99+' : '$n'),
          backgroundColor: p.accent,
          textColor: p.onAccent,
          child: icon,
        );
      },
    );
  }

  Widget _navIcon(int i, bool selected, AppPalette p) =>
      _badged(i, AppIcon(_items[i].$1, color: selected ? p.link : p.muted, strokeWidth: selected ? 2.3 : 1.8), p);

  Future<void> _select(int i) async {
    Haptic.tap();
    if (_items[i].$3 && !session.signedIn) {
      final ok = await requireAuth(context, reason: _reasons[i] ?? 'Sign in to continue.');
      if (!ok || !mounted) return;
    }
    if (i == _postIndex) {
      await _post();
      return;
    }
    setState(() => _index = i);
  }

  /// Post is an action, not a page: it opens the posting flow (or seller setup) straight away.
  Future<void> _post() async {
    if (!(session.profile?.isSeller ?? false)) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.sellerUpgrade)));
      return;
    }
    final posted = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const PostWizardScreen()));
    if (posted == true && mounted) {
      setState(() {
        _listingsEpoch++; // rebuilds the Listings tab so the new listing shows
        _index = _listingsIndex;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        // If the person signs out while on a gated tab, fall back to Home.
        final index = (!session.signedIn && _items[_index].$3) ? 0 : _index;
        final pages = [
          const HomeTab(),
          const CategoriesTab(),
          const SizedBox.shrink(), // Post is an action, see _post
          PostTab(key: ValueKey(_listingsEpoch)),
          const ConversationsScreen(),
        ];
        final body = Column(
          children: [
            if (_offline)
              Semantics(
                liveRegion: true,
                child: Container(
                  width: double.infinity,
                  color: p.ink,
                  padding: EdgeInsets.fromLTRB(Space.lg, MediaQuery.paddingOf(context).top + Space.sm, Space.lg, Space.sm),
                  child: Row(
                    children: [
                      AppIcon(AppIcons.wifiOff, size: 18, color: p.bg),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Text('You are offline. Showing what was already loaded.',
                            style: context.text.bodySmall?.copyWith(color: p.bg, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: _offline,
                child: IndexedStack(index: index, children: pages),
              ),
            ),
          ],
        );

        return LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 760;
          if (wide) {
            return Scaffold(
              body: Row(
                children: [
                  SafeArea(
                    child: NavigationRail(
                      selectedIndex: index,
                      labelType: NavigationRailLabelType.all,
                      onDestinationSelected: _select,
                      destinations: [
                        for (var i = 0; i < _items.length; i++)
                          NavigationRailDestination(icon: _navIcon(i, false, p), selectedIcon: _navIcon(i, true, p), label: Text(_items[i].$2)),
                      ],
                    ),
                  ),
                  VerticalDivider(color: p.border, width: 1),
                  Expanded(child: body),
                ],
              ),
            );
          }
          return Scaffold(
            body: body,
            bottomNavigationBar: AppBottomNav(
              index: index,
              onSelect: _select,
              slots: [
                for (var i = 0; i < _items.length; i++) NavSlot(icon: _items[i].$1, label: _items[i].$2, isAction: i == _postIndex),
              ],
              decorate: (i, icon) => _badged(i, icon, p),
            ),
          );
        });
      },
    );
  }
}
