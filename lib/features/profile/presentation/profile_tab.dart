import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/ui/powered_by.dart';
import '../../auth/data/models.dart';
import '../../auth/presentation/registration/registration_controller.dart';
import '../../auth/presentation/registration/registration_screen.dart';
import '../../auth/presentation/registration/user_avatar.dart';
import 'verification_screen.dart';
import 'edit_profile_screen.dart';
import 'public_profile_screen.dart';
import '../../analytics/analytics_screen.dart';
import '../../billing/billing_screen.dart';
import '../../listings/favorites_screen.dart';
import '../../notifications/badge_controller.dart';
import '../../notifications/notification_prefs_screen.dart';
import '../../notifications/notifications_screen.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = locator<ThemeController>();
    return SafeArea(
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final profile = session.profile;
          if (profile == null) return const SizedBox.shrink();
          return SingleChildScrollView(
            child: ContentWidth(
              maxWidth: 560,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: Space.xl),
                  Row(
                    children: [
                      UserAvatar(name: profile.displayName, path: profile.avatarPath, size: 80),
                      const SizedBox(width: Space.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(profile.displayName, style: context.text.headlineSmall),
                            if (profile.username != null) Text('@${profile.username}', style: context.text.bodyMedium?.copyWith(color: p.muted)),
                            const SizedBox(height: Space.sm),
                            _VerificationBadge(status: profile.verification),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if ((profile.bio ?? '').isNotEmpty) ...[
                    const SizedBox(height: Space.lg),
                    Text(profile.bio!, style: context.text.bodyLarge),
                  ],
                  const SizedBox(height: Space.xl),
                  _InfoRow(icon: AppIcons.cap, text: profile.collegeName ?? 'No university set'),
                  if (profile.campusName != null) _InfoRow(icon: AppIcons.mapPin, text: profile.campusName!),
                  _InfoRow(icon: profile.isSeller ? AppIcons.store : AppIcons.bag, text: profile.isSeller ? 'Seller account' : 'Buyer account'),
                  if (profile.isSeller && profile.trialDaysLeft != null)
                    _InfoRow(
                      icon: AppIcons.clock,
                      text: profile.trialDaysLeft == 0
                          ? 'Free trial ended'
                          : 'Free trial: ${profile.trialDaysLeft} ${profile.trialDaysLeft == 1 ? 'day' : 'days'} left',
                    ),
                  const SizedBox(height: Space.xl),
                  if (!profile.isSeller)
                    AppButton(
                      label: 'Become a seller',
                      leading: AppIcon(AppIcons.store, size: 20, color: p.onAccent),
                      onPressed: () => Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.sellerUpgrade))),
                    ),
                  if (profile.isSeller &&
                      (profile.verification == VerificationStatus.notVerified || profile.verification == VerificationStatus.rejected))
                    AppButton(
                      label: 'Verify your identity',
                      leading: AppIcon(AppIcons.shieldCheck, size: 20, color: p.onAccent),
                      onPressed: () =>
                          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VerificationScreen())),
                    ),
                  const SizedBox(height: Space.xl),
                  const Divider(),
                  _Tile(icon: AppIcons.user, label: 'View my public profile', onTap: () => _push(context, PublicProfileScreen(userId: profile.id))),
                  const Divider(),
                  _Tile(icon: AppIcons.camera, label: 'Edit profile and privacy', onTap: () => _push(context, const EditProfileScreen())),
                  const Divider(),
                  _Tile(icon: AppIcons.bookmark, label: 'Saved items', onTap: () => _push(context, const FavoritesScreen())),
                  const Divider(),
                  ListenableBuilder(
                    listenable: locator<BadgeController>(),
                    builder: (_, __) {
                      final n = locator<BadgeController>().unreadNotifications;
                      return _Tile(icon: AppIcons.bell, label: n > 0 ? 'Notifications ($n new)' : 'Notifications', onTap: () => _push(context, const NotificationsScreen()));
                    },
                  ),
                  const Divider(),
                  _Tile(icon: AppIcons.filter, label: 'Notification settings', onTap: () => _push(context, const NotificationPrefsScreen())),
                  if (profile.isSeller) ...[
                    const Divider(),
                    _Tile(icon: AppIcons.chart, label: 'Seller analytics', onTap: () => _push(context, const AnalyticsScreen())),
                    const Divider(),
                    _Tile(icon: AppIcons.card, label: 'Billing and plans', onTap: () => _push(context, const BillingScreen())),
                  ],
                  const Divider(),
                  _Tile(
                    icon: theme.isDark(context) ? AppIcons.sun : AppIcons.moon,
                    label: theme.isDark(context) ? 'Switch to light mode' : 'Switch to dark mode',
                    onTap: () {
                      Haptic.toggle();
                      theme.toggle(context);
                    },
                  ),
                  const Divider(),
                  _Tile(
                    icon: AppIcons.info,
                    label: 'About UNI-SHOP',
                    onTap: () => showModalBottomSheet<void>(
                      context: context,
                      builder: (c) => const SafeArea(child: _AboutSheet()),
                    ),
                  ),
                  const Divider(),
                  _Tile(icon: AppIcons.logOut, label: 'Sign out', onTap: () => _confirmSignOut(context)),
                  const Divider(),
                  const SizedBox(height: Space.lg),
                  const Center(child: PoweredBy()),
                  const Center(child: PoweredBySocial()),
                  const SizedBox(height: Space.xl),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _push(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _confirmSignOut(BuildContext context) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sign out?', style: c.text.headlineSmall),
              const SizedBox(height: Space.sm),
              Text('You can sign back in any time. You will stop receiving push notifications on this phone.', style: c.text.bodyLarge?.copyWith(color: c.palette.muted)),
              const SizedBox(height: Space.xl),
              AppButton(label: 'Sign out', onPressed: () => Navigator.pop(c, true)),
              const SizedBox(height: Space.md),
              AppButton(label: 'Cancel', variant: AppButtonVariant.outlined, onPressed: () => Navigator.pop(c, false)),
            ],
          ),
        ),
      ),
    );
    if (ok == true) await session.signOut();
  }
}

class _VerificationBadge extends StatelessWidget {
  const _VerificationBadge({required this.status});
  final VerificationStatus status;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (label, color, icon) = switch (status) {
      VerificationStatus.verified => ('Verified', p.success, AppIcons.shieldCheck),
      VerificationStatus.pending => ('Under review', p.link, AppIcons.clock),
      VerificationStatus.rejected => ('Not approved', p.error, AppIcons.alert),
      VerificationStatus.notVerified => ('Not verified', p.muted, AppIcons.shieldCheck),
    };
    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs + 1),
        decoration: BoxDecoration(borderRadius: Radii.rSm, border: Border.all(color: color)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(icon, size: 16, color: color),
            const SizedBox(width: Space.xs + 2),
            Text(label, style: context.text.labelMedium?.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});
  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: Row(children: [
          AppIcon(icon, size: 20, color: context.palette.muted),
          const SizedBox(width: Space.md),
          Expanded(child: Text(text, style: context.text.bodyLarge)),
        ]),
      );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        minVerticalPadding: Space.md,
        leading: AppIcon(icon, color: context.palette.ink),
        title: Text(label, style: context.text.titleMedium),
        trailing: AppIcon(AppIcons.chevronRight, color: context.palette.muted),
        onTap: () {
          Haptic.tap();
          onTap();
        },
      );
}

class _AboutSheet extends StatelessWidget {
  const _AboutSheet();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BrandMark(height: 72),
          const SizedBox(height: Space.sm),
          Text('The student marketplace for Malawian colleges and universities.',
              textAlign: TextAlign.center, style: context.text.bodyLarge?.copyWith(color: context.palette.muted)),
          const SizedBox(height: Space.sm),
          Text('Version 0.1.0', style: context.text.bodySmall),
          const SizedBox(height: Space.lg),
          const PoweredBy(),
          const PoweredBySocial(),
        ],
      ),
    );
  }
}
