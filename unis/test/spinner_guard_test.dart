import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/theme/tokens.dart';
import 'package:uni_shop/core/ui/app_spinner.dart';

/// Keeps spinners and icons on one scale: spinners come from AppSpinner, icons from AppIcon, and Flutter's
/// own dropdown arrows are sized explicitly.
void main() {
  Iterable<(String, int, String)> scan(RegExp re, {Set<String> skip = const {}}) sync* {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final path = f.path.replaceAll('\\', '/');
      if (!path.endsWith('.dart') || skip.contains(path)) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (re.hasMatch(lines[i])) yield (path, i + 1, lines[i].trim());
      }
    }
  }

  test('no raw progress indicators outside app_spinner.dart', () {
    final bad = scan(RegExp(r'\b(Circular|Linear)ProgressIndicator\('), skip: {'lib/core/ui/app_spinner.dart'});
    expect(bad, isEmpty, reason: 'Use AppSpinner:\n${bad.join('\n')}');
  });

  test('no Material Icons or raw Icon widgets', () {
    final bad = scan(RegExp(r'\bIcons\.[a-z]|(?<![A-Za-z])Icon\('));
    expect(bad, isEmpty, reason: 'Use AppIcon with AppIcons:\n${bad.join('\n')}');
  });

  test('dropdown buttons set their arrow size', () {
    final bad = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final text = f.readAsStringSync();
      for (final m in RegExp(r'DropdownButton(FormField)?<[^>]*>\(').allMatches(text)) {
        final end = (m.end + 600).clamp(0, text.length);
        if (!text.substring(m.end, end).contains('iconSize')) bad.add(f.path);
      }
    }
    expect(bad, isEmpty, reason: 'Pass iconSize: AppIconSize.md to DropdownButton:\n${bad.join('\n')}');
  });

  testWidgets('AppSpinner snaps to the icon scale', (tester) async {
    for (final (asked, expected) in [(16.0, 16.0), (18.0, 20.0), (22.0, 24.0), (28.0, 32.0), (32.0, 32.0)]) {
      await tester.pumpWidget(MaterialApp(home: Center(child: AppSpinner(size: asked))));
      final box = tester.getSize(find.byType(AppSpinner));
      expect(box, Size(expected, expected), reason: 'asked $asked');
    }
  });

  test('AppSpinner stroke grows with size and stays between 2 and 4', () {
    expect(AppSpinner.strokeFor(16), 2);
    expect(AppSpinner.strokeFor(20), 2.5);
    expect(AppSpinner.strokeFor(32), 4);
    expect(AppSpinner.strokeFor(100), 4);
    expect(AppIconSize.snap(20), AppIconSize.md);
  });
}
