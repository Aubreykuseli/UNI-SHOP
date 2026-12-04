import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/di/service_locator.dart';
import 'core/services/app_links_service.dart';
import 'core/services/debug_network.dart';
import 'core/services/moderation_sync.dart';
import 'core/services/notification_service.dart';
import 'features/notifications/badge_controller.dart';

/// Stores the Supabase session in the Android Keystore / iOS Keychain instead of
/// plain shared preferences.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage();

  static const _key = 'unishop.supabase.session';
  static const _storage = FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() => _storage.containsKey(key: _key);

  @override
  Future<String?> accessToken() => _storage.read(key: _key);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: _key);

  @override
  Future<void> persistSession(String persistSessionString) => _storage.write(key: _key, value: persistSessionString);
}

Future<void> _bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Pictures are never cached: every image is fetched and shown exactly as it is stored.
  PaintingBinding.instance.imageCache
    ..maximumSize = 0
    ..maximumSizeBytes = 0;
  // Real addresses like /l/ID instead of /#/l/ID. Does nothing outside the web build.
  usePathUrlStrategy();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
    httpClient: LoggingHttpClient(),
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      // The web build keeps the session in the browser's own storage.
      localStorage: kIsWeb ? null : SecureSessionStorage(),
    ),
  );
  unawaited(NetworkDiagnostics.run());
  await setupLocator();
  await NotificationService.init();
  NotificationService.bindHandlers();
  locator<ModerationSync>()
    ..loadCached()
    ..refreshIfStale();
  unawaited(AppLinksService.init());
  locator<BadgeController>(); // starts listening for unread counts
  unawaited(session.init());
  runApp(const UniShopApp());
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.sentryDsn.isEmpty) {
    await _bootstrap();
    return;
  }
  await SentryFlutter.init(
    (options) {
      options.dsn = AppConfig.sentryDsn;
      options.sendDefaultPii = false;
      options.tracesSampleRate = 0.2;
      options.environment = kReleaseMode ? 'production' : 'development';
      options.release = 'unishop@0.1.0+1';
    },
    appRunner: _bootstrap,
  );
}
