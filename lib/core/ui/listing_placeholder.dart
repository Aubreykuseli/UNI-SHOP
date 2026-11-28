import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'layout.dart';

/// Stands in for a listing photo that is missing or cannot load: the UNI-SHOP logo mark, sized to
/// the space it is given (about a third of the shorter side, never wider than 55% of the width),
/// so it looks right on a 52 pixel thumbnail and on a full width hero card.
class ListingImagePlaceholder extends StatelessWidget {
  const ListingImagePlaceholder({super.key});

  static const _aspect = 720 / 431; // logo mark width / height

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth.isFinite ? box.maxWidth : 120.0;
      final h = box.maxHeight.isFinite ? box.maxHeight : 120.0;
      final markHeight = math.min(math.min(w, h) * 0.33, w * 0.55 / _aspect).clamp(10.0, 96.0);
      return Container(
        width: double.infinity,
        height: double.infinity,
        color: p.surfaceAlt,
        alignment: Alignment.center,
        child: ExcludeSemantics(child: Opacity(opacity: 0.65, child: BrandMark(height: markHeight))),
      );
    });
  }
}
