import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keeps the type scale unified: widgets must use the theme text roles (see AppType in tokens.dart) and
/// must not set their own font sizes. A few places are allowed because their size is not body text.
void main() {
  const allowed = <String>{
    'lib/core/theme/app_theme.dart', // defines the roles
    'lib/core/theme/tokens.dart', // defines the scale
    'lib/core/ui/layout.dart', // logo wordmark
    'lib/features/splash/splash_screen.dart', // logo wordmark, sized from the screen
    'lib/features/auth/presentation/registration/user_avatar.dart', // initials scale with the avatar
    'lib/features/chat/emoji_panel.dart', // emoji glyphs
    'lib/features/home/presentation/listing_card.dart', // card height maths uses the scale constants
    'lib/core/ui/charts.dart', // chart axis labels use AppType.micro
  };

  test('no raw font sizes outside the allowed files', () {
    final bad = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final path = f.path.replaceAll('\\', '/');
      if (!path.endsWith('.dart') || allowed.contains(path)) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        if (RegExp(r'fontSize:\s*[0-9]').hasMatch(l)) bad.add('$path:${i + 1}: ${l.trim()}');
      }
    }
    expect(bad, isEmpty, reason: 'Use a theme text role instead of a raw fontSize:\n${bad.join('\n')}');
  });

  test('only the three approved font weights are used', () {
    final bad = <String>[];
    final ok = RegExp(r'FontWeight\.w(500|700|800)\b');
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        for (final m in RegExp(r'FontWeight\.\w+').allMatches(lines[i])) {
          if (!ok.hasMatch(m.group(0)!)) bad.add('${f.path}:${i + 1}: ${m.group(0)}');
        }
      }
    }
    expect(bad, isEmpty, reason: 'Use w500, w700 or w800 only:\n${bad.join('\n')}');
  });
}
