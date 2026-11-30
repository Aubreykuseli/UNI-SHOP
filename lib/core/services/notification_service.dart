import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';

import '../../features/auth/data/profile_repository.dart';
import '../navigation/app_navigator.dart';

@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

/// Firebase Cloud Messaging token lifecycle: register on sign in, refresh when
/// Firebase rotates the token, delete on sign out. Dispatch happens server side.
class NotificationService {
  NotificationService(this._profiles);
  final ProfileRepository _profiles;

  static bool _available = false;
  String? _token;
  bool _listening = false;

  static Future<void> init() async {
    // Push is only set up for the Android and iOS apps. The web build skips it.
    if (kIsWeb) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      _available = true;
    } catch (e) {
      // Firebase is not configured yet (google-services.json missing). The app still runs.
      debugPrint('Firebase unavailable: $e');
    }
  }

  /// Foreground banner, tap on a background push, and the push that launched the app.
  static void bindHandlers() {
    if (!_available) return;
    FirebaseMessaging.onMessage.listen((m) {
      // Chat messages never raise an in-app alert. They arrive as a push (system tray) only.
      if (m.data['type'] == 'message') return;
      final n = m.notification;
      AppNavigator.messengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text([n?.title, n?.body].whereType<String>().join(': ')),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(label: 'Open', onPressed: () => AppNavigator.open(m.data)),
        ));
    });
    FirebaseMessaging.onMessageOpenedApp.listen((m) => AppNavigator.open(m.data));
    FirebaseMessaging.instance.getInitialMessage().then((m) {
      if (m != null) Future<void>.delayed(const Duration(seconds: 3), () => AppNavigator.open(m.data));
    });
  }

  Future<void> registerForCurrentUser() async {
    if (!_available) return;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      final token = await messaging.getToken();
      if (token == null) return;
      _token = token;
      await _profiles.saveDeviceToken(token, defaultTargetPlatform.name);
      if (!_listening) {
        _listening = true;
        messaging.onTokenRefresh.listen((t) async {
          _token = t;
          try {
            await _profiles.saveDeviceToken(t, defaultTargetPlatform.name);
          } catch (_) {}
        });
      }
    } catch (e) {
      debugPrint('Push registration failed: $e');
    }
  }

  Future<void> unregister() async {
    if (!_available) return;
    try {
      final token = _token ?? await FirebaseMessaging.instance.getToken();
      if (token != null) await _profiles.deleteDeviceToken(token);
      await FirebaseMessaging.instance.deleteToken();
      _token = null;
    } catch (e) {
      debugPrint('Push unregister failed: $e');
    }
  }
}
