import 'core/ui/app_scaffold.dart';
import 'package:flutter/material.dart';

import 'core/di/service_locator.dart';
import 'core/navigation/app_navigator.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/tokens.dart';
import 'core/ui/buttons.dart';
import 'core/ui/icons.dart';
import 'core/ui/state_message.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/auth/presentation/registration/registration_screen.dart';
import 'features/auth/presentation/registration/registration_controller.dart';
import 'features/home/presentation/home_shell.dart';
import 'features/splash/splash_screen.dart';

class UniShopApp extends StatelessWidget {
  const UniShopApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeController = locator<ThemeController>();
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) => MaterialApp(
        title: 'UNI-SHOP',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: themeController.mode,
        navigatorKey: AppNavigator.key,
        scaffoldMessengerKey: AppNavigator.messengerKey,
        home: const RootGate(),
      ),
    );
  }
}

/// Decides what the person sees from the session state alone:
/// splash, sign in, finish profile, or the app (guests included).
class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool _splashDone = false;

  @override
  Widget build(BuildContext context) {
    if (!_splashDone) return SplashScreen(onDone: () => setState(() => _splashDone = true));

    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (!session.signedIn) {
          return session.guestMode ? const HomeShell() : const LoginScreen();
        }
        if (!session.ready || (session.profileLoading && session.profile == null)) return const _LoadingScreen();
        final profile = session.profile;
        if (session.profileFailed || profile == null) return const _ProfileErrorScreen();
        if (!profile.profileCompleted) {
          return const RegistrationScreen(mode: WizardMode.social);
        }
        return const HomeShell();
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) => const AppScaffold(body: Center(child: CircularProgressIndicator()));
}

class _ProfileErrorScreen extends StatelessWidget {
  const _ProfileErrorScreen();

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: StateMessage(
                icon: AppIcons.wifiOff,
                title: 'We could not load your account',
                message: 'Check your connection and try again.',
                actionLabel: 'Try again',
                onAction: session.refreshProfile,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Space.xl),
              child: AppButton(label: 'Sign out', variant: AppButtonVariant.text, onPressed: session.signOut),
            ),
          ],
        ),
      ),
    );
  }
}
