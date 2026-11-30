import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/network_status.dart';
import '../session/session_controller.dart';
import 'topic_bus.dart';

/// The one live connection of the app.
///
/// It listens to row changes on the server (Supabase Realtime) and turns them into [Topic]s on the
/// [TopicBus]; screens subscribe to topics and reload quietly. Row security applies to every change,
/// so a person only hears about rows they may read.
///
/// What keeps it dependable:
///  * One channel for the whole app (not one per screen), rebuilt when the person signs in or out.
///  * A dropped or failed connection retries by itself with a growing delay (2s up to 60s).
///  * After any reconnect, returning from the background, or the network coming back, every topic is
///    poked once, so anything missed while away is picked up.
///  * In the background for more than 90 seconds the socket is closed (battery and server load), and
///    it is reopened on return.
///  * A slow heartbeat re-checks the listings every few minutes while the app is open. That covers
///    changes the database cannot announce, such as a seller's plan ending (which hides their listings
///    without touching the listing rows).
class RealtimeHub with WidgetsBindingObserver {
  RealtimeHub(this._client, this._session, this.bus, {NetworkStatus? network}) : _network = network;

  final SupabaseClient _client;
  final SessionController _session;
  final TopicBus bus;
  final NetworkStatus? _network;

  static const _backgroundGrace = Duration(seconds: 90);
  static const _heartbeat = Duration(minutes: 3);
  static final _random = math.Random();

  RealtimeChannel? _channel;
  String? _channelUser;
  int _generation = 0;
  int _retries = 0;
  bool _started = false;
  bool _foreground = true;
  bool _everSubscribed = false;
  Timer? _retryTimer;
  Timer? _backgroundTimer;
  Timer? _heartbeatTimer;
  Timer? _resumeTimer;
  StreamSubscription<void>? _reconnectSub;
  LiveSubscription? _profileSub;

  /// True while the live channel is connected.
  final ValueNotifier<bool> connected = ValueNotifier<bool>(false);

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_onSession);
    _reconnectSub = _network?.onReconnect.listen((_) => _reconnectNow());
    // My own profile (verification result, role, name) is kept fresh without anyone calling refresh.
    _profileSub = bus.listen({Topic.profile, Topic.verification}, _session.refreshProfileQuietly, every: const Duration(seconds: 1), settle: const Duration(milliseconds: 250));
    _heartbeatTimer = Timer.periodic(_heartbeat, (_) {
      // A random delay (up to 40 s) spreads thousands of phones over time instead of all at once.
      Timer(Duration(milliseconds: _random.nextInt(40000)), () {
        if (_foreground && _started) {
          bus.emit(Topic.listings);
          bus.emit(Topic.reviews);
        }
      });
    });
    _connect();
  }

  void dispose() {
    if (!_started) return;
    _started = false;
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_onSession);
    _reconnectSub?.cancel();
    _profileSub?.cancel();
    _heartbeatTimer?.cancel();
    _resumeTimer?.cancel();
    _backgroundTimer?.cancel();
    _retryTimer?.cancel();
    _disconnect();
  }

  // --- connection -----------------------------------------------------------------------------

  void _onSession() {
    final uid = _client.auth.currentUser?.id;
    if (uid == _channelUser && _channel != null) return;
    _connect();
  }

  void _reconnectNow() {
    _retries = 0;
    _connect();
  }

  void _disconnect() {
    _generation++;
    _retryTimer?.cancel();
    final ch = _channel;
    _channel = null;
    _channelUser = null;
    connected.value = false;
    if (ch != null) {
      // Fire and forget: a failure to say goodbye changes nothing.
      unawaited(_client.removeChannel(ch).catchError((_) => 'error'));
    }
  }

  void _connect() {
    _disconnect();
    if (!_started || !_foreground) return;
    final uid = _client.auth.currentUser?.id;
    final gen = _generation;
    final ch = _client.channel('live:${uid ?? 'guest'}:$gen');

    void watch(String table, Topic topic, {String? userColumn}) {
      ch.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        filter: userColumn == null || uid == null ? null : PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: userColumn, value: uid),
        callback: (_) => bus.emit(topic),
      );
    }

    // Public data everyone sees. Only the small tables that almost never change are pushed. The busy ones
    // (the listings everyone browses) are NOT pushed to every phone: with thousands of people online each
    // change would be checked and sent once per phone and every phone would reload at the same moment.
    // Those are refreshed by the heartbeat below (with a random delay) and when a screen is opened.
    watch('categories', Topic.catalog);
    watch('colleges', Topic.catalog);
    watch('campuses', Topic.catalog);
    watch('plans', Topic.catalog);
    // Data that belongs to the signed in person (row security lets only their own rows through).
    if (uid != null) {
      watch('favorites', Topic.favorites, userColumn: 'user_id');
      watch('subscriptions', Topic.billing, userColumn: 'user_id');
      watch('payments', Topic.billing, userColumn: 'user_id');
      watch('profiles', Topic.profile, userColumn: 'id');
      watch('verification_requests', Topic.verification, userColumn: 'user_id');
      watch('notification_preferences', Topic.alertPrefs, userColumn: 'user_id');
      // Everything below is filtered to my own rows, so the server only has to look at changes that matter to me.
      watch('listings', Topic.listings, userColumn: 'owner_id');
      watch('deals', Topic.deals, userColumn: 'buyer_id');
      watch('deals', Topic.deals, userColumn: 'seller_id');
      watch('reviews', Topic.reviews, userColumn: 'seller_id');
      watch('recommendations', Topic.reviews, userColumn: 'recommended_id');
      watch('user_blocks', Topic.listings, userColumn: 'blocker_id'); // blocking someone hides their listings from me
    }

    _channel = ch;
    _channelUser = uid;
    ch.subscribe((status, error) {
      if (gen != _generation) return; // an older channel that was already replaced
      switch (status) {
        case RealtimeSubscribeStatus.subscribed:
          _retries = 0;
          connected.value = true;
          // The first connect is covered by the screens' own first load. Every later one may have
          // missed changes, so everything reloads once.
          if (_everSubscribed) _emitAllSoon();
          _everSubscribed = true;
        case RealtimeSubscribeStatus.channelError:
        case RealtimeSubscribeStatus.timedOut:
          connected.value = false;
          if (error != null) debugPrint('[live] ${status.name}: $error');
          _scheduleRetry(gen);
        case RealtimeSubscribeStatus.closed:
          connected.value = false;
      }
    });
  }

  /// After an outage or a long sleep many phones come back together. A short random delay keeps them from
  /// all reloading in the same second.
  void _emitAllSoon() {
    _resumeTimer?.cancel();
    _resumeTimer = Timer(Duration(milliseconds: 200 + _random.nextInt(4000)), () {
      if (_started) bus.emitAll();
    });
  }

  void _scheduleRetry(int gen) {
    if (!_started || !_foreground || gen != _generation) return;
    _retryTimer?.cancel();
    final seconds = math.min(60, 2 << math.min(_retries, 5)); // 2, 4, 8, 16, 32, 60
    _retries++;
    // Plus up to 50% random, so a server restart does not bring every phone back in the same second.
    final wait = Duration(milliseconds: seconds * 1000 + _random.nextInt(seconds * 500));
    _retryTimer = Timer(wait, () {
      if (gen == _generation) _connect();
    });
  }

  // --- app lifecycle ------------------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _backgroundTimer?.cancel();
        final wasAway = !_foreground;
        _foreground = true;
        if (wasAway && _channel == null) _connect();
        // Even when the socket survived, events may have been dropped while the phone slept.
        _emitAllSoon();
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _backgroundTimer?.cancel();
        _backgroundTimer = Timer(_backgroundGrace, () {
          _foreground = false;
          _disconnect();
        });
      case AppLifecycleState.inactive:
        break; // a call, the notification shade or a permission dialog: stay connected
    }
  }
}
