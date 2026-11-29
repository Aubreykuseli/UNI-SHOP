import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/ui/verified_badge.dart';
import '../../auth/presentation/login_screen.dart';
import '../../auth/presentation/registration/registration_controller.dart';
import '../../auth/presentation/registration/registration_screen.dart';
import '../../auth/presentation/registration/user_avatar.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../data/top_seller.dart';

/// Shown to guests only, under the hero carousel: why UNI-SHOP, plus the two ways in.
class WelcomeStrip extends StatelessWidget {
  const WelcomeStrip({super.key});

  static const _points = [
    (AppIcons.tag, 'Post free', 'Your first 4 listings cost nothing.'),
    (AppIcons.message, 'Chat', 'Message sellers and buyers in the app.'),
    (AppIcons.mapPin, 'Meet on campus', 'Hand over where you study.'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rLg, border: Border.all(color: p.border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Buy and sell on campus', style: context.text.titleLarge),
          const SizedBox(height: Space.md),
          for (final (icon, title, body) in _points)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(padding: const EdgeInsets.only(top: 2), child: AppIcon(icon, size: 20, color: p.link)),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '$title. ', style: context.text.titleMedium),
                        TextSpan(text: body, style: context.text.bodyMedium?.copyWith(color: p.muted)),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Space.sm),
          Row(children: [
            Expanded(
              child: AppButton(
                label: 'Create account',
                compact: true,
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.email))),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: 'Sign in',
                variant: AppButtonVariant.outlined,
                compact: true,
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LoginScreen())),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

/// Row of trusted sellers: avatar, name, verified badge, rating and live listing count.
/// Hidden when there are none or the list cannot load.
class TopSellersSection extends StatelessWidget {
  const TopSellersSection({super.key, required this.future});

  final Future<List<TopSeller>> future;

  static const _cardWidth = 148.0;

  /// Seller text grows with the font size only up to this much, so cards stay compact.
  static const maxTextScale = 1.2;

  static TextScaler scalerOf(BuildContext context) => MediaQuery.textScalerOf(context).clamp(maxScaleFactor: maxTextScale);

  /// Card height: border, padding, avatar, then single-line text rows of fixed line height.
  static double cardHeight(TextScaler s) =>
      2 /* border */ + 4 /* slack for font rounding */ + Space.md * 2 + 56 + Space.sm + s.scale(14.5) * 1.3 + 2 + s.scale(12) * 1.4 + 2 + s.scale(12) * 1.3 + 2 + s.scale(12) * 1.3 + 2;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: FutureBuilder<List<TopSeller>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError || (snap.connectionState == ConnectionState.done && (snap.data ?? []).isEmpty)) return const SizedBox.shrink();
          final items = snap.data;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
                child: Semantics(header: true, child: Text('Top sellers', style: context.text.titleLarge)),
              ),
              SizedBox(
                height: cardHeight(scalerOf(context)) + Space.sm * 2,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
                  itemCount: items?.length ?? 3,
                  separatorBuilder: (_, __) => const SizedBox(width: Space.md),
                  itemBuilder: (_, i) => SizedBox(width: _cardWidth, height: cardHeight(scalerOf(context)), child: items == null ? const Skeleton() : _SellerCard(seller: items[i])),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SellerCard extends StatelessWidget {
  const _SellerCard({required this.seller});

  final TopSeller seller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final listings = '${seller.listingCount} ${seller.listingCount == 1 ? 'listing' : 'listings'}';
    final rating = seller.hasRating ? '${seller.ratingAvg.toStringAsFixed(1)} (${seller.ratingCount})' : 'New seller';
    final scaler = TopSellersSection.scalerOf(context);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: Semantics(
      button: true,
      excludeSemantics: true,
      label: [
        seller.name,
        seller.verified ? 'verified' : 'not verified',
        seller.hasRating ? 'rated ${seller.ratingAvg.toStringAsFixed(1)} from ${seller.ratingCount} reviews' : 'no reviews yet',
        listings,
      ].join(', '),
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: () {
          Haptic.tap();
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PublicProfileScreen(userId: seller.id)));
        },
        child: Container(
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border), color: p.surface),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              UserAvatar(name: seller.name, path: seller.avatarPath, size: 56),
              const SizedBox(height: Space.sm),
              Text(seller.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, strutStyle: const StrutStyle(fontSize: 14.5, height: 1.3, forceStrutHeight: true), style: context.text.titleMedium?.copyWith(fontSize: 14.5, height: 1.3)),
              const SizedBox(height: 2),
              SizedBox(height: scaler.scale(12) * 1.4, child: FittedBox(fit: BoxFit.scaleDown, child: VerifiedBadge(verified: seller.verified))),
              const SizedBox(height: 2),
              SizedBox(
                height: scaler.scale(12) * 1.3,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (seller.hasRating) ...[AppIcon(AppIcons.star, size: 14, color: Brand.orange, filled: true), const SizedBox(width: 4)],
                  Flexible(child: Text(rating, maxLines: 1, overflow: TextOverflow.ellipsis, strutStyle: const StrutStyle(fontSize: 12, height: 1.3, forceStrutHeight: true), style: context.text.bodySmall?.copyWith(fontSize: 12, height: 1.3))),
                ]),
              ),
              const SizedBox(height: 2),
              Text(listings, maxLines: 1, overflow: TextOverflow.ellipsis, strutStyle: const StrutStyle(fontSize: 12, height: 1.3, forceStrutHeight: true), style: context.text.bodySmall?.copyWith(fontSize: 12, height: 1.3, color: p.muted)),
            ],
          ),
        ),
      ),
    ));
  }
}

/// Closing card for buyers: invites them to become sellers (opens seller setup).
class StartSellingCard extends StatelessWidget {
  const StartSellingCard({super.key});

  static const _navy = Color(0xFF1E3550);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(color: _navy, borderRadius: Radii.rLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            AppIcon(AppIcons.store, size: 26, color: Brand.orange),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text('Start selling', style: context.text.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: Space.sm),
          Text(
            'Your first 4 listings are free. Sell products or offer services to students on campus.',
            style: context.text.bodyMedium?.copyWith(color: const Color(0xFFD5DBE3)),
          ),
          const SizedBox(height: Space.lg),
          AppButton(
            label: 'Start selling',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.sellerUpgrade))),
          ),
        ],
      ),
    );
  }
}
