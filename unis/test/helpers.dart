import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uni_shop/core/di/service_locator.dart';
import 'package:uni_shop/core/services/notification_service.dart';
import 'package:uni_shop/core/services/offline_cache.dart';
import 'package:uni_shop/core/session/session_controller.dart';
import 'package:uni_shop/core/theme/app_theme.dart';
import 'package:uni_shop/core/theme/tokens.dart';
import 'package:uni_shop/features/auth/data/auth_repository.dart';
import 'package:uni_shop/features/auth/data/catalog_repository.dart';
import 'package:uni_shop/features/auth/data/profile_repository.dart';
import 'package:uni_shop/features/home/data/listings_repository.dart';

/// Registers the app services against a Supabase client that never touches the network.
/// Widgets under test only read local state, so no request is sent.
Future<SupabaseClient> setUpTestLocator() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await locator.reset();
  final client = SupabaseClient('http://localhost:54321', 'test-anon-key');
  final cache = OfflineCache(prefs, client);
  final profiles = ProfileRepository(client);
  final auth = AuthRepository(client);
  locator
    ..registerSingleton<SupabaseClient>(client)
    ..registerSingleton<SharedPreferences>(prefs)
    ..registerSingleton<ThemeController>(ThemeController(prefs))
    ..registerSingleton<OfflineCache>(cache)
    ..registerSingleton<AuthRepository>(auth)
    ..registerSingleton<ProfileRepository>(profiles)
    ..registerSingleton<CatalogRepository>(CatalogRepository(client, cache))
    ..registerSingleton<ListingsRepository>(ListingsRepository(client))
    ..registerSingleton<SessionController>(SessionController(client, profiles, auth, NotificationService(profiles)));
  return client;
}

/// A plain Material theme with the app palette, so tests do not need to download fonts.
Widget testApp(Widget child) => MaterialApp(
      theme: ThemeData(useMaterial3: true, extensions: const [AppPalette.light]),
      home: child,
    );
