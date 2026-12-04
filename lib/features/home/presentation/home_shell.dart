import '../../../web/web_history.dart';
import '../../../core/utils/formatters.dart';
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
import 'home_tab.dart';
import '../../chat/conversations_screen.dart';
import '../../notifications/badge_controller.dart';
import '../../listings/listings_tab.dart';
import 'sellers_screen.dart';
import '../../posting/post_wizard_screen.dart';

/// Bottom navigation on phones, a rail on tablets and landscape.
/// Home, Browse, Post, Messages and Sellers. Alerts live in the top bar bell. Guests can use Home and Browse; the rest asks them to sign in.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final Set<int> _visited = {0};

  static const _postIndex = 2;
  static const _browseIndex = 1;

  // (icon, label, needs an account)
  static const _items = [
    (AppIcons.home, 'Home', false),
    (AppIcons.compass, 'Browse', false),
    (AppIcons.plus, 'Post', true),
    (AppIcons.message, 'Messages', true),
    (AppIcons.users, 'Sellers', false),
  ];

  static const _reasons = {
    2: 'Create an account to post products and services.',
    3: 'Create an account to message buyers and sellers.',
  };

  int _listingsEpoch = 0;

  @override
  void initState() {
    super.initState();
    AppNavigator.tabRequest.addListener(_onTabRequest);
    AppNavigator.markReady();
    WebHistory.instance.shellReady();
  }

  void _onTabRequest() {
    final r = AppNavigator.tabRequest.value;
    if (r == null || !mounted) return;
    if (_items[r.tab].$3 && !session.signedIn) return;
    setState(() => _index = r.tab);
    WebHistory.instance.setTab(r.tab);
  }

  @override
  void dispose() {
    AppNavigator.tabRequest.removeListener(_onTabRequest);
    WebHistory.instance.shellGone();
    super.dispose();
  }

  Widget _badged(int i, Widget icon, AppPalette p) {
    if (i != 3) return icon;
    return ListenableBuilder(
      listenable: locator<BadgeController>(),
      builder: (_, __) {
        final badges = locator<BadgeController>();
        final n = badges.unreadMessages;
        return Badge(
          isLabelVisible: n > 0,
          label: Text(formatCount(n)),
          backgroundColor: p.accent,
          textColor: p.onAccent,
          child: icon,
        );
      },
    );
  }

  Widget _navIcon(int i, bool selected, AppPalette p) =>
      _badged(i, AppIcon(_items[i].$1, color: selected ? p.link : p.muted, strokeWidth: selected ? 2.3 : 1.8), p);

  Widget _postButton(AppPalette p) => Semantics(
        label: 'Post a listing',
        child: Container(
          width: 56,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(16)),
          child: AppIcon(AppIcons.plus, size: 30, color: p.onAccent, strokeWidth: 2.8),
        ),
      );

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
    WebHistory.instance.setTab(i);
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
        _listingsEpoch++; // rebuilds the Browse tab so the new listing shows at the top
        _index = _browseIndex;
      });
      WebHistory.instance.setTab(_browseIndex);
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
        // A tab is built the first time it is opened and then kept alive. Building all of them at start
        // meant every launch fired every tab's requests at once (feed, hero, counts, chats, sellers).
        _visited.add(index);
        Widget lazy(int i, Widget Function() build) => _visited.contains(i) ? build() : const SizedBox.shrink();
        final pages = [
          HomeTab(active: index == 0),
          lazy(1, () => ListingsTab(key: ValueKey(_listingsEpoch))),
          const SizedBox.shrink(), // Post is an action, see _post
          session.signedIn ? lazy(3, () => const ConversationsScreen()) : const SizedBox.shrink(),
          lazy(4, () => const SellersScreen()),
        ];
        final body = Column(
          children: [
            Expanded(child: IndexedStack(index: index, children: pages)),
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
                          if (i == _postIndex)
                            // Post is a big label-free button, as in the bottom bar.
                            NavigationRailDestination(
                              padding: const EdgeInsets.symmetric(vertical: Space.sm),
                              icon: _postButton(p),
                              selectedIcon: _postButton(p),
                              label: const SizedBox.shrink(),
                            )
                          else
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
