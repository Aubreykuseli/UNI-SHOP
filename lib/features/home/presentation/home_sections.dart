import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/rail_arrows.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/ui/verified_badge.dart';
import '../../auth/presentation/registration/registration_controller.dart';
import '../../auth/presentation/registration/registration_screen.dart';
import '../../auth/presentation/registration/user_avatar.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../data/top_seller.dart';

/// Row of trusted sellers: avatar, name, verified badge, rating and live listing count.
/// Hidden when there are none or the list cannot load.
class TopSellersSection extends StatelessWidget {
  const TopSellersSection({super.key, required this.future});

  final Future<List<TopSeller>> future;

  static const _cardWidth = 148.0;

  /// Seller text grows with the font size only up to this much, so cards stay compact.
  static const maxTextScale = kMaxTextScale;

  static TextScaler scalerOf(BuildContext context) => MediaQuery.textScalerOf(context).clamp(maxScaleFactor: maxTextScale);

  /// Card height: border, padding, avatar, then single-line text rows of fixed line height.
  static double cardHeight(TextScaler s) =>
      2 /* border */ + 4 /* slack for font rounding */ + Space.md * 2 + 56 + Space.sm + s.scale(AppType.titleS) * 1.3 + 2 + s.scale(AppType.caption) * 1.4 + 2 + s.scale(AppType.caption) * 1.3 + 2 + s.scale(AppType.caption) * 1.3 + 2;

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
                child: RailArrows(
                  label: 'sellers',
                  builder: (context, controller) => ListView.separated(
                    controller: controller,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
                    itemCount: items?.length ?? 3,
                    separatorBuilder: (_, __) => const SizedBox(width: Space.md),
                    itemBuilder: (_, i) => SizedBox(width: _cardWidth, height: cardHeight(scalerOf(context)), child: items == null ? const Skeleton() : _SellerCard(seller: items[i])),
                  ),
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
              Text(seller.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, strutStyle: const StrutStyle(fontSize: AppType.titleS, height: 1.3, forceStrutHeight: true), style: context.text.titleSmall?.copyWith(height: 1.3)),
              const SizedBox(height: 2),
              SizedBox(height: scaler.scale(AppType.caption) * 1.4, child: FittedBox(fit: BoxFit.scaleDown, child: VerifiedBadge(verified: seller.verified))),
              const SizedBox(height: 2),
              SizedBox(
                height: scaler.scale(12) * 1.3,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (seller.hasRating) ...[AppIcon(AppIcons.star, size: 14, color: Brand.orange, filled: true), const SizedBox(width: 4)],
                  Flexible(child: Text(rating, maxLines: 1, overflow: TextOverflow.ellipsis, strutStyle: const StrutStyle(fontSize: AppType.caption, height: 1.3, forceStrutHeight: true), style: context.text.bodySmall?.copyWith(height: 1.3))),
                ]),
              ),
              const SizedBox(height: 2),
              Text(listings, maxLines: 1, overflow: TextOverflow.ellipsis, strutStyle: const StrutStyle(fontSize: AppType.caption, height: 1.3, forceStrutHeight: true), style: context.text.bodySmall?.copyWith(height: 1.3, color: p.muted)),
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
