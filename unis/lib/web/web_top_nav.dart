import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../core/di/service_locator.dart';
import '../core/theme/app_theme.dart';
import '../core/navigation/app_navigator.dart';
import '../core/theme/tokens.dart';
import '../core/ui/buttons.dart';
import '../core/ui/icons.dart';
import '../core/ui/layout.dart';
import '../core/utils/formatters.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/registration/registration_controller.dart';
import '../features/auth/presentation/registration/registration_screen.dart';
import '../features/auth/presentation/registration/user_avatar.dart';
import '../features/home/data/listings_repository.dart';
import '../features/notifications/badge_controller.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/posting/my_listings_screen.dart';
import '../features/profile/presentation/profile_menu.dart';
import 'web_layout.dart';
import 'web_pages.dart';
import 'web_routes.dart';

/// The sticky top bar of the website: logo, the page links, then search, messages, post button, alerts, theme switch
/// and the account button. Saved listings and the seller dashboard are in the account menu.
///
/// The links are Home, Browse and Sellers, then Products, Services, Trending, New arrivals, My campus
/// (people with a university set), My listings (sellers), About and Contact. The one for the page that is open
/// is highlighted. They take the room between the logo and the buttons: the ones that do not fit go into a
/// More menu at the end, so the bar never overflows or needs sideways scrolling at any width.
class WebTopNav extends StatefulWidget {
  const WebTopNav({super.key, required this.tier, required this.tab, required this.uri, required this.actions});

  final WebTier tier;
  final ValueListenable<int> tab;

  /// Address of the page open on top of the tabs (for example /about or /search?type=product), with its query.
  /// Null when none has an address.
  final ValueListenable<Uri?> uri;
  final WebActions actions;

  @override
  State<WebTopNav> createState() => _WebTopNavState();
}

class _WebTopNavState extends State<WebTopNav> {
  /// Every control in the bar (search, buttons, icon buttons, avatar) is this tall.
  static const double _h = 44 * kWebCompact;
  static const double _gap = Space.sm;

  void _openSearch() => AppNavigator.openBrowseSearch();

  void _signIn() => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));

  void _register() =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.email)));

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final desktop = widget.tier == WebTier.desktop;
    final badges = locator<BadgeController>();

    final logo = Semantics(
      button: true,
      label: 'UNI-SHOP home',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rSm,
        onTap: () => widget.actions.select(0),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: Space.xs, vertical: Space.xs),
          child: BrandLockup(markHeight: 32, fontSize: AppType.brand),
        ),
      ),
    );

    final iconStyle = IconButton.styleFrom(
      fixedSize: const Size(_h, _h),
      minimumSize: const Size(_h, _h),
      padding: EdgeInsets.zero,
    );

    Widget iconAction({required String icon, required String tooltip, required VoidCallback onTap, int badge = 0}) {
      return IconButton(
        tooltip: tooltip,
        style: iconStyle,
        onPressed: onTap,
        icon: Badge(
          isLabelVisible: badge > 0,
          label: Text(formatCount(badge)),
          backgroundColor: p.accent,
          textColor: p.onAccent,
          child: AppIcon(icon, color: p.ink),
        ),
      );
    }

    // Every link of the bar, in the order they are dropped into More when there is no room (last first).
    List<_NavItem> items(int tab, Uri? uri) {
      final profile = session.profile;
      final signedIn = session.signedIn;
      final active = WebRoutes.navKeyFor(uri, collegeId: profile?.collegeId);
      _NavItem tabItem(String key, String label, int index, {int badge = 0}) =>
          _NavItem(key: key, label: label, selected: tab == index && active == null, badge: badge, onTap: () => widget.actions.select(index));
      _NavItem searchItem(String key, String label, ListingFilters filters, {String? title}) => _NavItem(
            key: key,
            label: label,
            selected: active == key,
            onTap: () => widget.actions.search(filters, title: title ?? label, autofocus: false),
          );
      _NavItem pageItem(String key, String label, Widget page) =>
          _NavItem(key: key, label: label, selected: active == key, onTap: () => widget.actions.open(page));
      return [
        tabItem('home', 'Home', 0),
        tabItem('browse', 'Browse', 1),
        tabItem('sellers', 'Sellers', 4),
        searchItem('products', 'Products', const ListingFilters(type: 'product')),
        searchItem('services', 'Services', const ListingFilters(type: 'service')),
        searchItem('trending', 'Trending', const ListingFilters(sort: SortOrder.popular)),
        searchItem('new', 'New arrivals', const ListingFilters()),
        if (signedIn && profile?.collegeId != null)
          searchItem(
            'campus',
            'My campus',
            ListingFilters(collegeId: profile!.collegeId, collegeName: profile.collegeName),
            title: profile.collegeName ?? 'My campus',
          ),
        if (signedIn && (profile?.isSeller ?? false)) pageItem('my-listings', 'My listings', const MyListingsScreen()),
        pageItem('about', 'About', const WebInfoPage.about()),
        pageItem('contact', 'Contact', const WebInfoPage.contact()),
      ];
    }

    return Material(
      color: p.bg,
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: WebBreakpoints.maxShellWidth),
            child: SizedBox(
              height: WebBreakpoints.navHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: ListenableBuilder(
                  listenable: Listenable.merge([session, badges]),
                  builder: (context, _) {
                    final signedIn = session.signedIn;
                    final profile = session.profile;
                    return Row(
                      children: [
                        logo,
                        SizedBox(width: desktop ? Space.xl : Space.md),
                        // The links share the space between the logo and the buttons. The ones that do not fit
                        // move into the More menu (see _NavLinks).
                        Expanded(
                          child: ValueListenableBuilder<int>(
                            valueListenable: widget.tab,
                            builder: (context, tab, _) => ValueListenableBuilder<Uri?>(
                              valueListenable: widget.uri,
                              builder: (context, uri, _) => _NavLinks(items: items(tab, uri), compact: !desktop, height: _h),
                            ),
                          ),
                        ),
                        if (desktop)
                          AppButton(
                            label: 'Post listing',
                            expand: false,
                            height: _h,
                            leading: AppIcon(AppIcons.plus, size: 20, color: p.onAccent, strokeWidth: 2.6),
                            onPressed: widget.actions.post,
                          )
                        else
                          IconButton.filled(
                            tooltip: 'Post a listing',
                            style: IconButton.styleFrom(
                              backgroundColor: p.accent,
                              foregroundColor: p.onAccent,
                              fixedSize: const Size(_h, _h),
                              minimumSize: const Size(_h, _h),
                              padding: EdgeInsets.zero,
                            ),
                            onPressed: widget.actions.post,
                            icon: AppIcon(AppIcons.plus, color: p.onAccent, strokeWidth: 2.6),
                          ),
                        const SizedBox(width: _gap),
                        iconAction(icon: AppIcons.search, tooltip: 'Search products and services', onTap: _openSearch),
                        const SizedBox(width: _gap),
                        iconAction(
                          icon: AppIcons.message,
                          tooltip: badges.unreadMessages > 0 ? 'Messages, ${formatCount(badges.unreadMessages)} new' : 'Messages',
                          badge: badges.unreadMessages,
                          onTap: () => widget.actions.select(3),
                        ),
                        const SizedBox(width: _gap),
                        iconAction(
                          icon: AppIcons.bell,
                          tooltip: badges.unreadNotifications > 0 ? 'Alerts, ${formatCount(badges.unreadNotifications)} new' : 'Alerts',
                          badge: badges.unreadNotifications,
                          onTap: () => widget.actions.openAuthed(const NotificationsScreen(), 'Create an account to see your alerts.'),
                        ),
                        const SizedBox(width: _gap),
                        Builder(builder: (themeContext) {
                          final theme = locator<ThemeController>();
                          final dark = theme.isDark(themeContext);
                          return IconButton(
                            style: iconStyle,
                            tooltip: dark ? 'Switch to light mode' : 'Switch to dark mode',
                            onPressed: () => theme.toggle(themeContext),
                            icon: AppIcon(dark ? AppIcons.sun : AppIcons.moon, color: p.ink),
                          );
                        }),
                        const SizedBox(width: _gap),
                        if (signedIn)
                          Builder(builder: (btnContext) {
                            return Semantics(
                              button: true,
                              label: 'Account menu',
                              excludeSemantics: true,
                              child: InkResponse(
                                radius: 28,
                                onTap: () {
                                  final box = btnContext.findRenderObject() as RenderBox;
                                  final anchor = box.localToGlobal(Offset.zero) & box.size;
                                  showProfileMenu(btnContext, anchor: anchor, web: true);
                                },
                                child: Container(
                                  width: _h,
                                  height: _h,
                                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.border, width: 1.5)),
                                  child: ClipOval(
                                    child: profile != null
                                        ? UserAvatar(name: profile.displayName, path: profile.avatarPath, size: _h)
                                        : Container(color: p.surfaceAlt, alignment: Alignment.center, child: AppIcon(AppIcons.user, size: 20, color: p.ink)),
                                  ),
                                ),
                              ),
                            );
                          })
                        else ...[
                          AppButton(label: 'Sign in', expand: false, compact: true, height: _h, variant: AppButtonVariant.outlined, onPressed: _signIn),
                          if (desktop) ...[
                            const SizedBox(width: _gap),
                            AppButton(label: 'Create account', expand: false, compact: true, height: _h, onPressed: _register),
                          ],
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One link of the top bar.
class _NavItem {
  const _NavItem({required this.key, required this.label, required this.selected, required this.onTap, this.badge = 0});

  final String key;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;
}

/// The links, as many as fit in the room they are given, then a More menu with the rest. The width of each
/// link is measured, so the split follows the real text size and the window width.
class _NavLinks extends StatelessWidget {
  const _NavLinks({required this.items, required this.compact, required this.height});

  final List<_NavItem> items;
  final bool compact;
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800);
    final scaler = MediaQuery.textScalerOf(context);
    final pad = compact ? Space.sm : Space.md;

    double textWidth(String t) {
      final tp = TextPainter(text: TextSpan(text: t, style: style), textDirection: TextDirection.ltr, maxLines: 1, textScaler: scaler)..layout();
      final w = tp.width;
      tp.dispose();
      return w;
    }

    // Padding on both sides, the gap after each link, and a little slack for rounding.
    double linkWidth(_NavItem i) => textWidth(i.label) + pad * 2 + Space.xs + 2;
    final moreWidth = textWidth('More') + 18 + Space.xs + pad * 2 + Space.xs + 2;

    return LayoutBuilder(builder: (context, box) {
      final room = box.maxWidth;
      var total = 0.0;
      for (final i in items) {
        total += linkWidth(i);
      }
      var shown = items.length;
      if (total > room) {
        var used = 0.0;
        shown = 0;
        for (final i in items) {
          final w = linkWidth(i);
          if (used + w > room - moreWidth) break;
          used += w;
          shown++;
        }
      }
      final visible = items.take(shown).toList();
      final hidden = items.skip(shown).toList();
      return ClipRect(
        child: Row(children: [
          for (final i in visible)
            _NavLink(label: i.label, selected: i.selected, compact: compact, height: height, badge: i.badge, onTap: i.onTap),
          if (hidden.isNotEmpty) _MoreMenu(items: hidden, compact: compact, height: height),
        ]),
      );
    });
  }
}

/// The "More" button of the top bar and the drop-down with the links that did not fit. It is highlighted
/// while the open page is one of them, and the open page is highlighted inside the list too.
class _MoreMenu extends StatelessWidget {
  const _MoreMenu({required this.items, required this.compact, required this.height});

  final List<_NavItem> items;
  final bool compact;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final selected = items.any((i) => i.selected);
    final unread = items.fold<int>(0, (n, i) => n + i.badge);
    final color = selected ? p.link : p.ink;
    return Semantics(
      label: unread > 0 ? 'More pages, $unread new' : 'More pages',
      child: PopupMenuButton<String>(
        tooltip: 'More pages',
        position: PopupMenuPosition.under,
        offset: const Offset(0, 4),
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: Radii.rMd, side: BorderSide(color: p.border)),
        onSelected: (key) => items.firstWhere((i) => i.key == key).onTap(),
        itemBuilder: (_) => [
          for (final i in items)
            PopupMenuItem<String>(
              value: i.key,
              height: 44,
              child: Row(children: [
                Expanded(
                  child: Text(
                    i.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleSmall?.copyWith(color: i.selected ? p.link : p.ink, fontWeight: i.selected ? FontWeight.w800 : FontWeight.w700),
                  ),
                ),
                if (i.badge > 0) ...[
                  const SizedBox(width: Space.md),
                  Badge(label: Text(formatCount(i.badge)), backgroundColor: p.accent, textColor: p.onAccent),
                ] else if (i.selected) ...[
                  const SizedBox(width: Space.md),
                  AppIcon(AppIcons.check, size: 18, color: p.link),
                ],
              ]),
            ),
        ],
        child: Container(
          height: height,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: compact ? Space.sm : Space.md),
          margin: const EdgeInsets.only(right: Space.xs),
          decoration: BoxDecoration(borderRadius: Radii.rMd, color: selected ? p.surfaceAlt : Colors.transparent),
          child: Badge(
            isLabelVisible: unread > 0,
            smallSize: 8,
            backgroundColor: p.accent,
            offset: const Offset(6, -2),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('More', maxLines: 1, style: t.titleSmall?.copyWith(color: color, fontWeight: selected ? FontWeight.w800 : FontWeight.w700)),
              const SizedBox(width: 2),
              AppIcon(AppIcons.chevronDown, size: 16, color: color),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One page link in the top bar: icon and label on desktop, icon only on tablets.
class _NavLink extends StatelessWidget {
  const _NavLink({
    required this.label,
    required this.selected,
    required this.compact,
    required this.height,
    required this.onTap,
    this.badge = 0,
  });

  final String label;
  final bool selected;
  final bool compact;
  final double height;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = selected ? p.link : p.ink;
    final text = Text(label, maxLines: 1, style: context.text.titleSmall?.copyWith(color: color, fontWeight: selected ? FontWeight.w800 : FontWeight.w700));
    return Semantics(
      button: true,
      selected: selected,
      label: badge > 0 ? '$label, ${formatCount(badge)} new' : label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: onTap,
        child: Container(
          height: height,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: compact ? Space.sm : Space.md),
          margin: const EdgeInsets.only(right: Space.xs),
          decoration: BoxDecoration(borderRadius: Radii.rMd, color: selected ? p.surfaceAlt : Colors.transparent),
          child: Badge(
            isLabelVisible: badge > 0,
            label: Text(formatCount(badge)),
            backgroundColor: p.accent,
            textColor: p.onAccent,
            offset: const Offset(10, -6),
            child: text,
          ),
        ),
      ),
    );
  }
}
