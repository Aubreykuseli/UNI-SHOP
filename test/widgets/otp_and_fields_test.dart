import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/ui/app_text_field.dart';
import 'package:uni_shop/core/ui/otp_field.dart';
import 'package:uni_shop/core/utils/moderation.dart';
import 'package:uni_shop/features/auth/presentation/registration/password_strength_meter.dart';

import '../helpers.dart';

void main() {
  group('OtpField', () {
    testWidgets('reports digits only and caps at six', (tester) async {
      String value = '';
      await tester.pumpWidget(testApp(Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: OtpField(onChanged: (v) => value = v)))));
      await tester.enterText(find.byType(TextField), '12ab34567');
      await tester.pump();
      expect(value, '123456');
    });
  });

  group('AppTextField moderation', () {
    testWidgets('flags offensive text, shows the message and clears when fixed', (tester) async {
      final flags = <bool>[];
      await tester.pumpWidget(testApp(Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Form(child: AppTextField(label: 'Bio', moderated: true, onFlagChanged: flags.add)),
        ),
      )));
      await tester.enterText(find.byType(TextFormField), 'what the fuck');
      await tester.pump();
      expect(flags.last, isTrue);
      expect(find.text(Moderation.message), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'Final year student at MUST');
      await tester.pump();
      expect(flags.last, isFalse);
      expect(find.text(Moderation.message), findsNothing);
    });

    testWidgets('password field toggles visibility', (tester) async {
      await tester.pumpWidget(testApp(const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: Form(child: AppTextField(label: 'Password', obscure: true))))));
      EditableText field() => tester.widget<EditableText>(find.byType(EditableText));
      expect(field().obscureText, isTrue);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(field().obscureText, isFalse);
    });
  });

  group('PasswordStrengthMeter', () {
    testWidgets('labels weak and strong passwords', (tester) async {
      await tester.pumpWidget(testApp(const Scaffold(body: PasswordStrengthMeter(password: 'abc'))));
      expect(find.text('Weak'), findsOneWidget);
      expect(find.textContaining('Needs:'), findsNothing);

      await tester.pumpWidget(testApp(const Scaffold(body: PasswordStrengthMeter(password: 'Good1234!LongerOne'))));
      expect(find.text('Strong'), findsOneWidget);
      expect(find.textContaining('Needs:'), findsNothing);
    });
  });
}
