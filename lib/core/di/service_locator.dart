import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/data/catalog_repository.dart';
import '../../features/auth/data/profile_repository.dart';
import '../../features/billing/billing_repository.dart';
import '../../features/chat/chat_repository.dart';
import '../../features/home/data/listings_repository.dart';
import '../../features/notifications/badge_controller.dart';
import '../../features/notifications/notifications_repository.dart';
import '../services/action_queue.dart';
import '../services/analytics_service.dart';
import '../services/moderation_sync.dart';
import '../services/offline_cache.dart';
import '../services/upload_service.dart';
import '../services/geo_service.dart';
import '../services/notification_service.dart';
import '../session/session_controller.dart';
import '../theme/app_theme.dart';

final GetIt locator = GetIt.instance;

Future<void> setupLocator() async {
  final prefs = await SharedPreferences.getInstance();
  final client = Supabase.instance.client;

  locator
    ..registerSingleton<SupabaseClient>(client)
    ..registerSingleton<SharedPreferences>(prefs)
    ..registerSingleton<ThemeController>(ThemeController(prefs))
    ..registerSingleton<OfflineCache>(OfflineCache(prefs, client))
    ..registerSingleton<ActionQueue>(ActionQueue(client, prefs))
    ..registerLazySingleton<UploadService>(() => UploadService(client))
    ..registerSingleton<ModerationSync>(ModerationSync(client, prefs))
    ..registerLazySingleton<AuthRepository>(() => AuthRepository(locator<SupabaseClient>()))
    ..registerLazySingleton<ProfileRepository>(() => ProfileRepository(locator<SupabaseClient>()))
    ..registerLazySingleton<CatalogRepository>(() => CatalogRepository(locator<SupabaseClient>(), locator<OfflineCache>()))
    ..registerLazySingleton<ListingsRepository>(() => ListingsRepository(locator<SupabaseClient>()))
    ..registerLazySingleton<ChatRepository>(() => ChatRepository(locator<SupabaseClient>()))
    ..registerLazySingleton<BillingRepository>(() => BillingRepository(locator<SupabaseClient>()))
    ..registerLazySingleton<NotificationsRepository>(() => NotificationsRepository(locator<SupabaseClient>()))
    ..registerLazySingleton<GeoService>(() => GeoService(locator<SupabaseClient>()))
    ..registerLazySingleton<AnalyticsService>(() => AnalyticsService(prefs, locator<ActionQueue>()))
    ..registerLazySingleton<NotificationService>(() => NotificationService(locator<ProfileRepository>()))
    ..registerSingleton<SessionController>(SessionController(
      locator<SupabaseClient>(),
      locator<ProfileRepository>(),
      locator<AuthRepository>(),
      locator<NotificationService>(),
    ))
    ..registerLazySingleton<BadgeController>(() => BadgeController(locator<SupabaseClient>(), locator<SessionController>()));

  // Send anything that was waiting for a connection as soon as someone is signed in.
  locator<SessionController>().addListener(() {
    if (locator<SessionController>().signedIn) locator<ActionQueue>().flush();
  });
}

SessionController get session => locator<SessionController>();
