import 'core/ui/app_scaffold.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'core/di/service_locator.dart';
import 'core/navigation/app_navigator.dart';
import 'core/services/auth_memory.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/tokens.dart';
import 'core/ui/buttons.dart';
import 'core/ui/icons.dart';
import 'core/ui/state_message.dart';
import 'features/auth/presentation/intro_screen.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/auth/presentation/registration/registration_screen.dart';
import 'features/auth/presentation/registration/registration_controller.dart';
import 'features/auth/presentation/welcome_screen.dart';
import 'web/adaptive_shell.dart';
import 'web/app_router.dart';
import 'web/web_zoom.dart';
import 'features/splash/splash_screen.dart';
import 'core/ui/app_spinner.dart';

class UniShopApp extends StatefulWidget {
  const UniShopApp({super.key});

  @override
  State<UniShopApp> createState() => _UniShopAppState();
}

class _UniShopAppState extends State<UniShopApp> {
  // The router objects live as long as the app, so theme changes never reset the page.
  final AppRouterDelegate _delegate = AppRouterDelegate(home: (_) => const RootGate());
  final AppRouteParser _parser = const AppRouteParser();

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeController = locator<ThemeController>();
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) => MaterialApp.router(
        title: 'UNI-SHOP',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: themeController.mode,
        scaffoldMessengerKey: AppNavigator.messengerKey,
        routeInformationParser: _parser,
        routerDelegate: _delegate,
        builder: (context, child) => MediaQuery(
          // One text size limit for the whole app and website (see kMaxTextScale).
          data: MediaQuery.of(context).copyWith(textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: kMaxTextScale)),
          child: WebZoom(child: child ?? const SizedBox.shrink()),
        ),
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
  // The website opens straight on Home: no splash screen on the web.
  bool _splashDone = kIsWeb;

  // The first-launch intro is for the app only. null = still reading the saved flag.
  bool? _introSeen = kIsWeb ? true : null;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      IntroSeen.read().then((seen) {
        if (mounted) setState(() => _introSeen = seen);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_splashDone) return SplashScreen(onDone: () => setState(() => _splashDone = true));

    return ListenableBuilder(
      listenable: Listenable.merge([session, WelcomeController.instance]),
      builder: (context, _) {
        if (!session.signedIn) {
          if (WelcomeController.instance.pending) Future<void>.microtask(WelcomeController.instance.clear);
          // First launch on the app: three intro screens before sign in.
          if (!session.guestMode && _introSeen == false) {
            return IntroScreen(
              onDone: () => setState(() => _introSeen = true),
              onGuest: () {
                setState(() => _introSeen = true);
                session.enterGuest();
              },
            );
          }
          if (!session.guestMode && _introSeen == null) return const _LoadingScreen();
          // On the web visitors browse as guests first; Sign in is in the top bar.
          return (session.guestMode || kIsWeb) ? const AdaptiveShell() : const LoginScreen();
        }
        if (!session.ready || (session.profileLoading && session.profile == null)) return const _LoadingScreen();
        final profile = session.profile;
        if (session.profileFailed || profile == null) return const _ProfileErrorScreen();
        if (!profile.profileCompleted) {
          return const RegistrationScreen(mode: WizardMode.social);
        }
        // Right after sign up: the welcome screen once, then the app.
        if (WelcomeController.instance.pending) return const WelcomeScreen();
        return const AdaptiveShell();
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) => const AppScaffold(body: Center(child: AppSpinner()));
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
