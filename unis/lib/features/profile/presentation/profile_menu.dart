import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/navigation/app_navigator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../web/web_zoom.dart';
import '../../auth/data/models.dart';
import '../../auth/presentation/registration/registration_controller.dart';
import '../../auth/presentation/registration/registration_screen.dart';
import '../../auth/presentation/registration/user_avatar.dart';
import '../../dashboard/dashboard_screen.dart';
import '../../listings/favorites_screen.dart';
import '../../notifications/badge_controller.dart';
import '../../settings/settings_screen.dart';
import 'profile_screen.dart';
import 'sign_out_sheet.dart';

/// Opens the account dropdown under the avatar in the top bar.
///
/// One flat list, each link lives only here or on the profile and settings screens, never twice:
///  header (display only), My profile, Saved listings, Seller dashboard / Become a seller, Settings, Sign out.
///
/// On the website ([web] true) the top bar has Post listing (which also starts seller setup), so buyers
/// do not get a Become a seller row there. Sellers get Seller dashboard in both layouts.
Future<void> showProfileMenu(BuildContext context, {required Rect anchor, bool web = false}) {
  anchor = toScaledSpace(anchor); // the website is drawn at 90%, menus are placed in that space
  final instant = context.reduceMotion;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close menu',
    barrierColor: Colors.black.withOpacity(0.2),
    transitionDuration: instant ? Duration.zero : const Duration(milliseconds: 160),
    pageBuilder: (_, __, ___) => _ProfileMenuPanel(anchor: anchor, web: web),
    transitionBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(alignment: Alignment.topRight, scale: Tween<double>(begin: 0.96, end: 1).animate(curved), child: child),
      );
    },
  );
}

class _ProfileMenuPanel extends StatefulWidget {
  const _ProfileMenuPanel({required this.anchor, this.web = false});
  final Rect anchor;
  final bool web;

  @override
  State<_ProfileMenuPanel> createState() => _ProfileMenuPanelState();
}

class _ProfileMenuPanelState extends State<_ProfileMenuPanel> {
  /// Closes the menu, then runs [action] with the navigator that was under it.
  void _go(Future<void> Function(NavigatorState nav) action) {
    final nav = Navigator.of(context);
    nav.pop();
    action(nav);
  }

  void _open(Widget page) {
    final nav = Navigator.of(context);
    nav.pop();
    final target = AppNavigator.contentNav ?? nav;
    if (identical(target, nav)) {
      nav.push(MaterialPageRoute<void>(builder: (_) => page));
    } else {
      target.popUntil((r) => r.isFirst);
      target.push(MaterialPageRoute<void>(builder: (_) => page));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final media = MediaQuery.of(context);
    final width = math.min(320.0, media.size.width - Space.lg * 2);
    final top = widget.anchor.bottom + Space.xs;
    final right = math.max(Space.sm, media.size.width - widget.anchor.right - Space.xs);
    final maxHeight = math.max(240.0, media.size.height - top - media.padding.bottom - Space.lg);
    final badges = locator<BadgeController>();

    return Stack(children: [
      Positioned(
        top: top,
        right: right,
        width: width,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            label: 'Account menu',
            child: Material(
              color: p.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: Radii.rLg, side: BorderSide(color: p.border)),
              clipBehavior: Clip.antiAlias,
              child: ListenableBuilder(
                listenable: Listenable.merge([session, badges]),
                builder: (context, _) {
                  final profile = session.profile;
                  if (profile == null) return const SizedBox(height: 72);
                  final isSeller = profile.isSeller;
                  return SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _Header(profile: profile),
                      Divider(height: 1, color: p.border),
                      _Row(icon: AppIcons.user, label: 'My profile', onTap: () => _open(const ProfileScreen())),
                      _Row(icon: AppIcons.heart, label: 'Saved listings', onTap: () => _open(const FavoritesScreen())),
                      Divider(height: 1, color: p.border),
                      if (isSeller)
                        _Row(icon: AppIcons.grid, label: 'Seller dashboard', onTap: () => _open(const DashboardScreen()))
                      else if (!widget.web)
                        _Row(
                          icon: AppIcons.store,
                          label: 'Become a seller',
                          onTap: () => _open(const RegistrationScreen(mode: WizardMode.sellerUpgrade)),
                        ),
                      if (isSeller || !widget.web) Divider(height: 1, color: p.border),
                      _Row(icon: AppIcons.settings, label: 'Settings', onTap: () => _open(const SettingsScreen())),
                      _Row(icon: AppIcons.logOut, label: 'Sign out', onTap: () => _go((nav) => confirmSignOut(nav.context))),
                    ]),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Who is signed in: photo, name, username and account type. Display only. Everything it could open
/// (My profile and the rest) is in the list below, so the name is not a second way in.
class _Header extends StatelessWidget {
  const _Header({required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      label: '${profile.displayName}, ${profile.isSeller ? 'seller' : 'buyer'} account',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Row(children: [
          UserAvatar(name: profile.displayName, path: profile.avatarPath, size: 48),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(profile.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
              if (profile.username != null) Text('@${profile.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: p.muted)),
              const SizedBox(height: Space.xs),
              Text(profile.isSeller ? 'Seller account' : 'Buyer account', style: context.text.labelMedium?.copyWith(color: p.link)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.onTap, this.expanded, this.indent = false, this.count = 0});

  final String icon;
  final String label;
  final VoidCallback onTap;

  /// Non-null for a row that opens and closes a group: shows an up or down chevron.
  final bool? expanded;
  final bool indent;
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      expanded: expanded,
      label: count > 0 ? '$label, ${formatNumber(count)} new' : label,
      excludeSemantics: true,
      child: InkWell(
        onTap: () {
          Haptic.tap();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: EdgeInsets.fromLTRB(indent ? Space.xl + Space.sm : Space.lg, Space.sm, Space.lg, Space.sm),
            child: Row(children: [
              AppIcon(icon, size: 22, color: p.ink),
              const SizedBox(width: Space.md),
              Expanded(child: Text(label, style: context.text.titleMedium?.copyWith(fontWeight: indent ? FontWeight.w700 : null))),
              if (count > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  constraints: const BoxConstraints(minWidth: 20),
                  decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(10)),
                  child: Text(formatCount(count), textAlign: TextAlign.center, style: context.text.labelSmall?.copyWith(color: p.onAccent)),
                ),
              if (expanded != null) AppIcon(expanded! ? AppIcons.chevronDown : AppIcons.chevronRight, size: 20, color: p.muted),
            ]),
          ),
        ),
      ),
    );
  }
}
