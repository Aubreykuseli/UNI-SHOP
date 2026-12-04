import 'package:flutter/material.dart';

import '../core/theme/tokens.dart';
import '../core/ui/icons.dart';
import '../core/utils/formatters.dart';
import '../features/auth/presentation/registration/user_avatar.dart';
import '../features/home/data/social_proof.dart';

/// Social proof for guests on the website home page. Two pieces share one loaded [SocialProof]:
///   [WebProofStats]  a slim strip of real numbers under the hero
///   [WebProofTrust]  three real reviews and the safety cues
/// Both hide themselves when the data is missing, fails to load or is too small to look credible.
/// Nothing here is written by hand: every number and quote comes from the database.
class WebProofStats extends StatelessWidget {
  const WebProofStats({super.key, required this.future});

  final Future<SocialProof?> future;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SocialProof?>(
      future: future,
      builder: (context, snap) {
        final proof = snap.data;
        if (proof == null || !proof.showStats) return const SizedBox.shrink();
        final p = context.palette;
        final t = context.text;
        final items = proof.stats.visible;
        return Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
          child: Semantics(
            container: true,
            label: 'UNI-SHOP in numbers: ${items.map((e) => '${formatNumber(e.$1)} ${e.$2.toLowerCase()}').join(', ')}',
            excludeSemantics: true,
            child: Container(
              decoration: BoxDecoration(color: p.surface, borderRadius: Radii.rLg, border: Border.all(color: p.border)),
              padding: const EdgeInsets.symmetric(vertical: Space.md, horizontal: Space.sm),
              child: IntrinsicHeight(
                child: Row(children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) VerticalDivider(width: 1, thickness: 1, color: p.border),
                    Expanded(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(formatNumber(items[i].$1), style: t.headlineMedium?.copyWith(color: p.ink)),
                        const SizedBox(height: 2),
                        Text(items[i].$2, textAlign: TextAlign.center, style: t.labelMedium?.copyWith(color: p.muted)),
                      ]),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

class WebProofTrust extends StatelessWidget {
  const WebProofTrust({super.key, required this.future});

  final Future<SocialProof?> future;

  static const _cues = <(String, String)>[
    (AppIcons.shieldCheck, 'Sellers can verify their identity and earn a badge'),
    (AppIcons.mapPin, 'Meet on campus, in a public place'),
    (AppIcons.flag, 'Report any listing or user in one tap'),
    (AppIcons.lock, 'Staff never ask for your password or codes'),
  ];

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SocialProof?>(
      future: future,
      builder: (context, snap) {
        // While loading, and if it fails, nothing shows: no spinner, no gap, no error for an optional section.
        final proof = snap.data;
        if (proof == null) return const SizedBox.shrink();
        final p = context.palette;
        final t = context.text;
        return Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, 0),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Space.xl),
            decoration: BoxDecoration(color: p.surface, borderRadius: Radii.rLg, border: Border.all(color: p.border)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text('Why students trust UNI-SHOP', style: t.titleLarge)),
              const SizedBox(height: Space.xs),
              Text(
                proof.showReviews
                    ? 'Real reviews from real students, and a few simple rules that keep deals safe.'
                    : 'A few simple rules that keep deals safe.',
                style: t.bodyMedium?.copyWith(color: p.muted),
              ),
              if (proof.showReviews) ...[
                const SizedBox(height: Space.lg),
                LayoutBuilder(builder: (context, box) {
                  final cards = [for (final r in proof.reviews.take(3)) _ReviewCard(review: r)];
                  if (box.maxWidth >= 640) {
                    return IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (var i = 0; i < cards.length; i++) ...[
                          if (i > 0) const SizedBox(width: Space.md),
                          Expanded(child: cards[i]),
                        ],
                      ]),
                    );
                  }
                  return Column(children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(height: Space.md),
                      cards[i],
                    ],
                  ]);
                }),
              ],
              const SizedBox(height: Space.lg),
              Wrap(spacing: Space.xl, runSpacing: Space.md, children: [
                for (final c in _cues)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(padding: const EdgeInsets.only(top: 1), child: AppIcon(c.$1, size: AppIconSize.md, color: p.success)),
                      const SizedBox(width: Space.sm),
                      Flexible(child: Text(c.$2, style: t.bodyMedium)),
                    ]),
                  ),
              ]),
            ]),
          ),
        );
      },
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review});

  final ProofReview review;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final r = review;
    final who = r.college == null ? r.name : '${r.name}, ${r.college}';
    return Semantics(
      container: true,
      label: '${r.rating} out of 5 stars. ${r.comment}. $who',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: Radii.rMd),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            for (var i = 1; i <= 5; i++)
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: AppIcon(AppIcons.star, size: AppIconSize.sm, color: i <= r.rating ? p.link : p.border, filled: i <= r.rating),
              ),
          ]),
          const SizedBox(height: Space.sm),
          Text(r.comment, maxLines: 5, overflow: TextOverflow.ellipsis, style: t.bodyLarge),
          const SizedBox(height: Space.md),
          Row(children: [
            UserAvatar(name: r.name, path: r.avatarPath, size: 40),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(who, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall),
                const SizedBox(height: 2),
                Row(children: [
                  if (r.verifiedPurchase) ...[
                    AppIcon(AppIcons.shieldCheck, size: AppIconSize.sm, color: p.success),
                    const SizedBox(width: Space.xs),
                    Flexible(child: Text('Confirmed purchase', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelMedium?.copyWith(color: p.success))),
                    Text('  ·  ', style: t.bodySmall),
                  ],
                  Flexible(child: Text(timeAgo(r.createdAt), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall)),
                ]),
              ]),
            ),
          ]),
        ]),
      ),
    );
  }
}
