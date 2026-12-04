import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/di/service_locator.dart';
import 'package:uni_shop/core/utils/moderation.dart';
import 'package:uni_shop/features/auth/presentation/auth_helpers.dart';
import 'package:uni_shop/features/auth/presentation/login_screen.dart';
import 'package:uni_shop/features/auth/presentation/registration/registration_controller.dart';
import 'package:uni_shop/features/auth/presentation/registration/registration_screen.dart';

import '../helpers.dart';

void main() {
  setUp(() async {
    await setUpTestLocator();
  });

  group('Login', () {
    testWidgets('shows inline errors for empty fields', (tester) async {
      await tester.pumpWidget(testApp(const LoginScreen()));
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pump();
      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsNothing);
    });

    testWidgets('guest button opens browsing without an account', (tester) async {
      await tester.pumpWidget(testApp(const LoginScreen()));
      expect(session.guestMode, isFalse);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue as guest'));
      await tester.tap(find.text('Continue as guest'));
      await tester.pump();
      expect(session.guestMode, isTrue);
      expect(session.signedIn, isFalse);
    });
  });

  group('Auth gate', () {
    testWidgets('asks guests to sign in or create an account', (tester) async {
      await tester.pumpWidget(testApp(Builder(
        builder: (context) => Scaffold(body: Center(child: TextButton(onPressed: () => requireAuth(context, reason: 'Create an account to message sellers.'), child: const Text('Message seller')))),
      )));
      await tester.tap(find.text('Message seller'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to continue'), findsOneWidget);
      expect(find.text('Create an account to message sellers.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Create account'), findsOneWidget);
    });
  });

  group('Registration wizard', () {
    testWidgets('validates the first step before moving on', (tester) async {
      await tester.pumpWidget(testApp(const RegistrationScreen(mode: WizardMode.email)));
      expect(find.text('Create your account'), findsOneWidget);
      expect(find.text('1/6'), findsNothing); // role is not chosen yet, so the step count is 5
      expect(find.text('1/5'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Next'));
      await tester.pump();
      expect(find.text('Enter your full name.'), findsOneWidget);
      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Enter your phone number.'), findsOneWidget);
      expect(find.text('Choose a username.'), findsOneWidget);
      // Still on step one.
      expect(find.text('Create your account'), findsOneWidget);
    });

    testWidgets('disables Next while a field has language that is not allowed', (tester) async {
      await tester.pumpWidget(testApp(const RegistrationScreen(mode: WizardMode.email)));
      await tester.enterText(find.widgetWithText(TextFormField, 'Full name'), 'fuck you');
      await tester.pump();
      expect(find.text(Moderation.message), findsOneWidget);
      final next = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Next'));
      expect(next.onPressed, isNull);

      await tester.enterText(find.widgetWithText(TextFormField, 'Full name'), 'Chikondi Banda');
      await tester.pump();
      final enabled = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Next'));
      expect(enabled.onPressed, isNotNull);
    });

    testWidgets('social mode starts with a shorter flow and a sign out option', (tester) async {
      await tester.pumpWidget(testApp(const RegistrationScreen(mode: WizardMode.social)));
      expect(find.text('Finish your profile'), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Email'), findsNothing);
    });
  });
}
