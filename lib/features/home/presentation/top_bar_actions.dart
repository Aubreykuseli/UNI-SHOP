import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../auth/presentation/auth_helpers.dart';
import '../../auth/presentation/registration/user_avatar.dart';
import '../../notifications/badge_controller.dart';
import '../../notifications/notifications_screen.dart';
import '../../profile/presentation/profile_screen.dart';

/// Notification bell and profile button for the top bar of every main tab.
/// Guests see a user icon; signed in people see their photo, or their initials without one.
class TopBarActions extends StatelessWidget {
  const TopBarActions({super.key});

  @override
  Widget build(BuildContext context) {
    final badges = locator<BadgeController>();
    return ListenableBuilder(
      listenable: Listenable.merge([session, badges]),
      builder: (context, _) {
        final p = context.palette;
        final signedIn = session.signedIn;
        final unread = signedIn ? badges.unreadNotifications : 0;
        final profile = session.profile;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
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
            Semantics(
              label: unread > 0 ? 'Notifications, $unread unread' : 'Notifications',
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: () async {
                      Haptic.tap();
                      if (!await requireAuth(context, reason: 'Sign in to see your notifications.')) return;
                      if (!context.mounted) return;
                      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()));
                    },
                    icon: AppIcon(AppIcons.bell, color: p.ink),
                  ),
                  if (unread > 0)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          constraints: const BoxConstraints(minWidth: 18),
                          decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(9), border: Border.all(color: p.bg, width: 1.5)),
                          child: Text(
                            unread > 99 ? '99+' : '$unread',
                            textAlign: TextAlign.center,
                            style: context.text.labelMedium?.copyWith(color: p.onAccent, fontSize: 10.5, height: 1.2),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Semantics(
              button: true,
              label: signedIn ? 'Your profile' : 'Sign in or create an account',
              excludeSemantics: true,
              child: InkResponse(
                radius: 26,
                onTap: () async {
                  Haptic.tap();
                  if (!await requireAuth(context, reason: 'Create an account to see and edit your profile.')) return;
                  if (!context.mounted) return;
                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProfileScreen()));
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
            ),
            const SizedBox(width: Space.xs),
          ],
        );
      },
    );
  }
}
