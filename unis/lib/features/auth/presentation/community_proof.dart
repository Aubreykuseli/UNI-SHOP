import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../home/data/listings_repository.dart';
import '../../home/data/social_proof.dart';
import 'registration/user_avatar.dart';

/// Loads the community figures once and shares them between screens (sign in, sign up, intro, welcome), so moving
/// through the flow never refetches. A failed load is retried the next time a screen asks.
abstract final class CommunityProofLoader {
  static Future<CommunityProof?>? _cached;
  static DateTime _at = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<CommunityProof?> load() {
    final fresh = DateTime.now().difference(_at) < const Duration(minutes: 5);
    if (_cached != null && fresh) return _cached!;
    _at = DateTime.now();
    return _cached = _fetch();
  }

  static Future<CommunityProof?> _fetch() async {
    try {
      if (!locator.isRegistered<ListingsRepository>()) return null;
      final proof = await locator<ListingsRepository>().communityProof();
      if (proof.show) return proof;
      _at = DateTime.fromMillisecondsSinceEpoch(0);
      return null;
    } catch (_) {
      _at = DateTime.fromMillisecondsSinceEpoch(0); // try again next time
      return null;
    }
  }
}

/// Overlapping profile photos (initials when a person has no photo), a "+N" chip and one line of text:
/// "Join 60+ students already on UNI-SHOP". Real members only. Hidden until there are enough of them
/// ([CommunityProof.minMembers]) and while loading, so it never shows a gap or a small number.
class CommunityProofStrip extends StatelessWidget {
  const CommunityProofStrip({super.key, this.onDark = false, this.centered = false, this.avatarSize = 36});

  /// On the navy photo panel: white text and white rings.
  final bool onDark;

  /// Centres the avatars and the text (phones). Left aligned on the website panel.
  final bool centered;
  final double avatarSize;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<CommunityProof?>(
      future: CommunityProofLoader.load(),
      builder: (context, snap) {
        final proof = snap.data;
        final still = context.reduceMotion;
        return AnimatedSize(
          duration: still ? Duration.zero : const Duration(milliseconds: 240),
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: still ? Duration.zero : const Duration(milliseconds: 320),
            child: proof == null || !proof.show
                ? const SizedBox(key: ValueKey('none'), width: double.infinity)
                : _Strip(key: const ValueKey('strip'), proof: proof, onDark: onDark, centered: centered, size: avatarSize),
          ),
        );
      },
    );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({super.key, required this.proof, required this.onDark, required this.centered, required this.size});

  final CommunityProof proof;
  final bool onDark;
  final bool centered;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final ring = onDark ? Colors.white : p.bg;
    final text = onDark ? Colors.white.withAlpha(220) : p.muted;
    final rounded = CommunityProof.roundDown(proof.total);
    final extra = CommunityProof.roundDown(proof.others);
    const ringWidth = 2.0;
    final overlap = size * 0.28;
    final outer = size + ringWidth * 2;

    Widget face(Widget child) => Container(
          width: outer,
          height: outer,
          decoration: BoxDecoration(shape: BoxShape.circle, color: ring),
          padding: const EdgeInsets.all(ringWidth),
          child: child,
        );

    final faces = <Widget>[
      for (final m in proof.members) face(UserAvatar(name: m.name, path: m.avatarPath, size: size, tinted: true)),
      if (extra > 0)
        face(Container(
          decoration: BoxDecoration(shape: BoxShape.circle, color: onDark ? Brand.navy : p.ink),
          alignment: Alignment.center,
          child: Text('$extra+', maxLines: 1, style: t.labelMedium?.copyWith(color: Colors.white, fontWeight: AppType.heavy, height: 1)),
        )),
    ];

    final stack = SizedBox(
      height: outer,
      width: outer + (faces.length - 1) * (outer - overlap),
      child: Stack(children: [
        for (var i = 0; i < faces.length; i++) Positioned(left: i * (outer - overlap), child: faces[i]),
      ]),
    );

    final label = rounded >= 10 ? 'Join $rounded+ students already on UNI-SHOP' : 'Students are already on UNI-SHOP';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          stack,
          const SizedBox(height: Space.sm),
          Text(label, textAlign: centered ? TextAlign.center : TextAlign.start, style: t.bodyMedium?.copyWith(color: text)),
        ],
      ),
    );
  }
}
