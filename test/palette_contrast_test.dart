import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/theme/tokens.dart';

double contrast(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final entry in {'light': AppPalette.light, 'dark': AppPalette.dark}.entries) {
    final p = entry.value;
    test('${entry.key}: the icon on the round Send button is readable (enabled and disabled)', () {
      expect(contrast(p.onAccent, p.accent), greaterThanOrEqualTo(4.5));
      expect(contrast(p.muted, p.surfaceAlt), greaterThanOrEqualTo(3.0));
    });
  }
}
