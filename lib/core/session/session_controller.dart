import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/data/models.dart';
import '../../features/auth/data/profile_repository.dart';
import '../di/service_locator.dart';
import '../services/auth_memory.dart';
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

  /// Errors the auth system reports on its own, for example the person pressed Cancel on Google's page and the
  /// browser came back to the app with an error. Sign in screens listen and show a short message.
  final StreamController<Object> _authErrors = StreamController<Object>.broadcast();
  Stream<Object> get authErrors => _authErrors.stream;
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
    }, onError: (Object e, StackTrace st) {
      // Without a handler an expired or cancelled sign in link would surface as an uncaught error.
      if (!_authErrors.isClosed) _authErrors.add(e);
      unawaited(reportError(e, st, where: 'auth_state'));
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
        _rememberSignIn(profile!);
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

  /// Keeps the first name and the method (email, Google or Facebook) for the "Continue as" shortcut.
  void _rememberSignIn(Profile p) {
    final name = (p.fullName ?? '').trim();
    if (name.isEmpty) return;
    final provider = (user?.appMetadata['provider'] as String?) ?? 'email';
    final method = (provider == 'google' || provider == 'facebook') ? provider : 'email';
    unawaited(LastSignIn.save(method: method, name: name, email: user?.email, avatarPath: p.avatarPath));
  }

  Future<void> refreshProfile() => _loadProfile();

  /// Reloads my profile without any loading state and without ever raising an error screen: used when
  /// the server tells us the row changed (for example the verification result). Notifies only when
  /// something the app shows actually changed.
  Future<void> refreshProfileQuietly() async {
    if (!signedIn) return;
    try {
      final fresh = await _profiles.fetchMine();
      if (fresh == null || fresh.id != user?.id) return;
      final old = profile;
      if (old != null && _same(old, fresh)) return;
      profile = fresh;
      profileFailed = false;
      notifyListeners();
    } catch (_) {/* keep what we have; the next change or the heartbeat tries again */}
  }

  static bool _same(Profile a, Profile b) =>
      a.id == b.id &&
      a.username == b.username &&
      a.fullName == b.fullName &&
      a.phone == b.phone &&
      a.gender == b.gender &&
      a.dateOfBirth == b.dateOfBirth &&
      a.bio == b.bio &&
      a.avatarPath == b.avatarPath &&
      a.coverPath == b.coverPath &&
      a.showUniversity == b.showUniversity &&
      a.allowRecommendations == b.allowRecommendations &&
      a.role == b.role &&
      a.collegeId == b.collegeId &&
      a.campusId == b.campusId &&
      a.collegeName == b.collegeName &&
      a.campusName == b.campusName &&
      a.sellerDisplayName == b.sellerDisplayName &&
      a.sellerWhatsapp == b.sellerWhatsapp &&
      a.sellerMeetingArea == b.sellerMeetingArea &&
      listEquals(a.sellerCategoryIds, b.sellerCategoryIds) &&
      a.verification == b.verification &&
      a.profileCompleted == b.profileCompleted;

  void enterGuest() {
    guestMode = true;
    notifyListeners();
  }

  /// Runs before signing out (for example to mark the person offline while they are still signed in).
  Future<void> Function()? beforeSignOut;

  Future<void> signOut() async {
    try {
      await beforeSignOut?.call();
    } catch (_) {}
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
    _authErrors.close();
    super.dispose();
  }
}
