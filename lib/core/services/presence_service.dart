import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../session/session_controller.dart';
import '../utils/formatters.dart';
import 'network_status.dart';

/// What we know about whether someone you chat with is around.
class PeerPresence {
  const PeerPresence({this.known = false, this.online = false, this.lastSeen});

  /// False when they hide their status (or have never opened the app), so nothing is shown.
  final bool known;
  final bool online;
  final DateTime? lastSeen;

  static const unknown = PeerPresence();

  /// "online", "last seen today at 14:05" and so on. Empty when unknown.
  String label([DateTime? now]) {
    if (!known) return '';
    if (online) return 'online';
    final t = lastSeen;
    if (t == null) return '';
    return lastSeenLabel(t, now ?? DateTime.now());
  }
}

String lastSeenLabel(DateTime t, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  final time = clockTime(t);
  if (diff <= 0) return 'last seen today at $time';
  if (diff == 1) return 'last seen yesterday at $time';
  final date = t.year == now.year ? '${t.day} ${shortDate(t).split(' ')[1]}' : shortDate(t);
  return 'last seen $date at $time';
}

/// Online status and last seen, like WhatsApp: while the app is open you ping every 90 seconds, and the
/// people you chat with see "online". When the app closes you are marked offline with the time.
/// If you switch the setting off you stop sharing and stop seeing other people's status.
class PresenceService with WidgetsBindingObserver {
  PresenceService(this._client, this._session, this._net);

  final SupabaseClient _client;
  final SessionController _session;
  final NetworkStatus _net;

  static const beatEvery = Duration(seconds: 90);

  /// Someone counts as online only if their last ping is this fresh (a phone that lost power never says goodbye).
  static const staleAfter = Duration(seconds: 200);

  /// My own "show online status and last seen" setting, kept live. The Settings switch and the chat
  /// screens listen to it, so a change here, on another device or on the server shows up everywhere at once.
  final ValueNotifier<bool> sharingNow = ValueNotifier<bool>(true);
  RealtimeChannel? _ownChannel;
  String? _ownUser;

  Timer? _timer;
  bool _foreground = true;
  bool _started = false;
  StreamSubscription<void>? _reconnect;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_sync);
    _session.beforeSignOut = goOffline;
    _reconnect = _net.onReconnect.listen((_) => _beat(true));
    _sync();
  }

  int _watchers = 0;

  /// Screens that show the switch (Settings, an open chat) call this when they appear and the returned
  /// function when they go away. The live channel to my own row only exists while at least one is open,
  /// so a phone with none open costs the server nothing (every ping would otherwise be sent back to it).
  VoidCallback watchSharing() {
    _watchers++;
    _watchOwn();
    var released = false;
    return () {
      if (released) return;
      released = true;
      _watchers--;
      if (_watchers <= 0) {
        _watchers = 0;
        _unwatchOwn();
      }
    };
  }

  void _watchOwn() {
    final uid = _client.auth.currentUser?.id;
    if (_watchers == 0) return;
    if (!_session.signedIn || uid == null) {
      _unwatchOwn();
      sharingNow.value = true;
      return;
    }
    if (uid != _ownUser) {
      _unwatchOwn();
      _ownUser = uid;
      _ownChannel = _client
          .channel('presence-own:$uid:${DateTime.now().microsecondsSinceEpoch}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'user_presence',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: uid),
            callback: (payload) {
              final share = payload.newRecord['share'];
              if (share is bool) sharingNow.value = share;
            },
          )
          .subscribe();
    }
    // Catch up on anything missed (first start, back from the background, connection returned).
    sharing().then((v) {
      if (_ownUser == uid) sharingNow.value = v;
    });
  }

  void _unwatchOwn() {
    final ch = _ownChannel;
    _ownChannel = null;
    _ownUser = null;
    if (ch != null) _client.removeChannel(ch);
  }

  void _sync() {
    _timer?.cancel();
    _timer = null;
    _watchOwn();
    if (!_session.signedIn || !_foreground) return;
    _beat(true);
    _timer = Timer.periodic(beatEvery, (_) => _beat(true));
  }

  Future<void> _beat(bool online) async {
    if (!_session.signedIn || !_net.online) return;
    try {
      await _client.rpc('presence_ping', params: {'p_online': online});
    } catch (_) {/* a missed ping only delays the status */}
  }

  /// Call just before signing out so the other person sees "last seen" straight away.
  Future<void> goOffline() => _beat(false);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (fg == _foreground) return;
    _foreground = fg;
    if (fg) {
      _sync();
    } else {
      _timer?.cancel();
      _timer = null;
      _beat(false);
    }
  }

  PeerPresence _fromRow(Map<String, dynamic>? r) {
    if (r == null) return PeerPresence.unknown;
    final seen = DateTime.tryParse((r['last_seen_at'] as String?) ?? '')?.toLocal();
    final fresh = seen != null && DateTime.now().difference(seen) < staleAfter;
    return PeerPresence(known: true, online: (r['online'] as bool? ?? false) && fresh, lastSeen: seen);
  }

  /// Re-evaluates a stored value as time passes (online turns into last seen when pings stop).
  PeerPresence refresh(PeerPresence p) {
    if (!p.known || !p.online || p.lastSeen == null) return p;
    final fresh = DateTime.now().difference(p.lastSeen!) < staleAfter;
    return fresh ? p : PeerPresence(known: true, online: false, lastSeen: p.lastSeen);
  }

  Future<PeerPresence> fetch(String userId) async {
    try {
      final r = await _client.from('user_presence').select('online, last_seen_at').eq('user_id', userId).maybeSingle();
      return _fromRow(r);
    } catch (_) {
      return PeerPresence.unknown;
    }
  }

  /// Live updates for one person. Returns the channel; remove it with [stopWatching].
  RealtimeChannel watch(String userId, void Function(PeerPresence) onChange) {
    return _client
        .channel('presence:$userId:${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'user_presence',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: userId),
          callback: (payload) => onChange(_fromRow(payload.newRecord.isEmpty ? null : payload.newRecord)),
        )
        .subscribe();
  }

  void stopWatching(RealtimeChannel ch) => _client.removeChannel(ch);

  Future<bool> sharing() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return true;
    try {
      final r = await _client.from('user_presence').select('share').eq('user_id', uid).maybeSingle();
      return (r?['share'] as bool?) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> setSharing(bool value) async {
    final before = sharingNow.value;
    sharingNow.value = value;
    try {
      await _client.rpc('set_presence_sharing', params: {'p_share': value});
    } catch (_) {
      sharingNow.value = before;
      rethrow;
    }
    if (value) {
      try {
        await _beat(true);
      } catch (_) {/* the next heartbeat sets it */}
    }
  }

  void dispose() {
    _unwatchOwn();
    _timer?.cancel();
    _reconnect?.cancel();
    _session.removeListener(_sync);
    WidgetsBinding.instance.removeObserver(this);
  }
}
