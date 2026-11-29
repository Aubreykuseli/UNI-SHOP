import 'dart:async';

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
import '../realtime/realtime_hub.dart';
import '../realtime/topic_bus.dart';
import '../services/action_queue.dart';
import '../services/analytics_service.dart';
import '../services/moderation_sync.dart';
import '../services/network_status.dart';
import '../services/offline_cache.dart';
import '../services/presence_service.dart';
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
    ..registerSingleton<NetworkStatus>(NetworkStatus())
    ..registerSingleton<OfflineCache>(OfflineCache(prefs, client))
    ..registerSingleton<ActionQueue>(ActionQueue(client, prefs))
    ..registerLazySingleton<UploadService>(() => UploadService(client))
    ..registerSingleton<ModerationSync>(ModerationSync(client, prefs))
    ..registerLazySingleton<AuthRepository>(() => AuthRepository(locator<SupabaseClient>()))
    ..registerLazySingleton<ProfileRepository>(() => ProfileRepository(locator<SupabaseClient>()))
    ..registerLazySingleton<CatalogRepository>(() => CatalogRepository(locator<SupabaseClient>(), locator<OfflineCache>()))
    ..registerLazySingleton<ListingsRepository>(() => ListingsRepository(locator<SupabaseClient>()))
    ..registerLazySingleton<ChatRepository>(() => ChatRepository(locator<SupabaseClient>(), cache: locator<OfflineCache>()))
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
    ..registerLazySingleton<BadgeController>(() => BadgeController(locator<SupabaseClient>(), locator<SessionController>()))
    ..registerSingleton<PresenceService>(PresenceService(locator<SupabaseClient>(), locator<SessionController>(), locator<NetworkStatus>()))
    ..registerSingleton<TopicBus>(TopicBus())
    ..registerSingleton<RealtimeHub>(RealtimeHub(locator<SupabaseClient>(), locator<SessionController>(), locator<TopicBus>(), network: locator<NetworkStatus>()));

  // Send anything that was waiting for a connection when the connection returns or someone signs in.
  locator<NetworkStatus>().onReconnect.listen((_) => locator<ActionQueue>().flush());
  locator<PresenceService>().start();
  locator<RealtimeHub>().start();
  locator<SessionController>().addListener(() {
    if (locator<SessionController>().signedIn) locator<ActionQueue>().flush();
  });
}

SessionController get session => locator<SessionController>();

/// Runs [onChange] (quietly, throttled) whenever any of [topics] changes on the server.
/// Call `cancel()` on the result in `dispose`. Does nothing where live updates are not set up (tests).
LiveSubscription liveRefresh(Set<Topic> topics, FutureOr<void> Function() onChange, {Duration every = const Duration(seconds: 3)}) =>
    locator.isRegistered<TopicBus>() ? locator<TopicBus>().listen(topics, onChange, every: every) : LiveSubscription.none();
