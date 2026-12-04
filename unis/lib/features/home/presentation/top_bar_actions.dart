import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../auth/presentation/auth_helpers.dart';
import '../../auth/presentation/registration/user_avatar.dart';
import '../../../core/utils/formatters.dart';
import '../../notifications/badge_controller.dart';
import '../../notifications/notifications_screen.dart';
import '../../profile/presentation/profile_menu.dart';

/// Theme switch and profile button for the top bar of every main tab. Home also shows a search icon ([showSearch]). The alerts bell (with its unread badge) sits here too.
/// Guests see a user icon; signed in people see their photo, or their initials without one.
class TopBarActions extends StatelessWidget {
  const TopBarActions({super.key, this.showSearch = false, this.onSearch});

  /// Shows a search icon before the theme switch; [onSearch] opens the search screen.
  final bool showSearch;
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    final badges = locator<BadgeController>();
    return ListenableBuilder(
      listenable: Listenable.merge([session, badges]),
      builder: (context, _) {
        final p = context.palette;
        final signedIn = session.signedIn;
        final profile = session.profile;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showSearch)
              IconButton(
                tooltip: 'Search products and services',
                onPressed: () {
                  Haptic.tap();
                  onSearch?.call();
                },
                icon: AppIcon(AppIcons.search, color: p.ink),
              ),
            Builder(builder: (bellContext) {
              final n = badges.unreadNotifications;
              return IconButton(
                tooltip: n > 0 ? 'Alerts, ${formatCount(n)} new' : 'Alerts',
                onPressed: () async {
                  Haptic.tap();
                  if (!await requireAuth(bellContext, reason: 'Create an account to see your alerts.')) return;
                  if (!bellContext.mounted) return;
                  await Navigator.of(bellContext).push(MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()));
                },
                icon: Badge(
                  isLabelVisible: n > 0,
                  label: Text(formatCount(n)),
                  backgroundColor: p.accent,
                  textColor: p.onAccent,
                  child: AppIcon(AppIcons.bell, color: p.ink),
                ),
              );
            }),
            Builder(builder: (context) {
              final theme = locator<ThemeController>();
              final dark = theme.isDark(context);
              return IconButton(
                tooltip: dark ? 'Switch to light mode' : 'Switch to dark mode',
                onPressed: () {
                  Haptic.tap();
                  theme.toggle(context);
                },
                icon: AppIcon(dark ? AppIcons.sun : AppIcons.moon, color: p.ink),
              );
            }),
            Builder(builder: (btnContext) {
              return Semantics(
                button: true,
                label: signedIn ? 'Account menu' : 'Sign in or create an account',
                excludeSemantics: true,
                child: InkResponse(
                  radius: 26,
                  onTap: () async {
                    Haptic.tap();
                    final box = btnContext.findRenderObject() as RenderBox;
                    final anchor = box.localToGlobal(Offset.zero) & box.size;
                    if (!await requireAuth(btnContext, reason: 'Create an account to see and edit your profile.')) return;
                    if (!btnContext.mounted) return;
                    await showProfileMenu(btnContext, anchor: anchor);
                  },
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.border, width: 1.5)),
                        child: ClipOval(
                          child: signedIn && profile != null
                              ? UserAvatar(name: profile.displayName, path: profile.avatarPath, size: 36)
                              : Container(color: p.surfaceAlt, alignment: Alignment.center, child: AppIcon(AppIcons.user, size: 20, color: p.ink)),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(width: Space.xs),
          ],
        );
      },
    );
  }
}
