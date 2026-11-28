import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/data/models.dart';
import '../../features/auth/data/profile_repository.dart';
import '../di/service_locator.dart';
import '../services/device_registry.dart';
import '../services/notification_service.dart';
import '../services/offline_cache.dart';
import '../utils/errors.dart';

/// Single source of truth for "who is using the app right now".
class SessionController extends ChangeNotifier {
  SessionController(this._client, this._profiles, this._auth, this._notifications);

  final SupabaseClient _client;
  final ProfileRepository _profiles;
  final AuthRepository _auth;
  final NotificationService _notifications;

  StreamSubscription<AuthState>? _sub;
  final Completer<void> _readyCompleter = Completer<void>();

  bool ready = false;
  bool profileLoading = false;
  bool profileFailed = false;
  bool guestMode = false;
  Profile? profile;

  bool get signedIn => _client.auth.currentUser != null;
  User? get user => _client.auth.currentUser;
  Future<void> whenReady() => _readyCompleter.future;

  Future<void> init() async {
    _sub = _client.auth.onAuthStateChange.listen((state) async {
      switch (state.event) {
        case AuthChangeEvent.signedIn:
          if (profile?.id != state.session?.user.id) await _loadProfile();
        case AuthChangeEvent.signedOut:
          profile = null;
          profileFailed = false;
          notifyListeners();
        default:
          break;
      }
    });
    if (signedIn) await _loadProfile();
    ready = true;
    if (!_readyCompleter.isCompleted) _readyCompleter.complete();
    notifyListeners();
  }

  Future<void> _loadProfile() async {
    profileLoading = true;
    profileFailed = false;
    notifyListeners();
    try {
      profile = await _profiles.fetchMine();
      profileFailed = profile == null;
      if (profile != null) {
        unawaited(_notifications.registerForCurrentUser());
        unawaited(DeviceRegistry(_client).register());
      }
    } catch (e, st) {
      profileFailed = true;
      unawaited(reportError(e, st, where: 'load_profile'));
    } finally {
      profileLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshProfile() => _loadProfile();

  void enterGuest() {
    guestMode = true;
    notifyListeners();
  }

  Future<void> signOut() async {
    await _notifications.unregister();
    await _auth.signOut();
    await locator<OfflineCache>().clearUserData();
    guestMode = false;
    profile = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
