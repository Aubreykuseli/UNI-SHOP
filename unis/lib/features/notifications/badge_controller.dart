import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/di/service_locator.dart';
import '../../core/services/network_status.dart';
import '../../core/session/session_controller.dart';

/// Unread counts for the Messages tab and the notification bell, kept live with
/// Supabase Realtime. Also marks incoming messages as delivered.
class BadgeController extends ChangeNotifier with WidgetsBindingObserver {
  BadgeController(this._client, this._session) {
    _session.addListener(_onSession);
    WidgetsBinding.instance.addObserver(this);
    if (locator.isRegistered<NetworkStatus>()) _reconnect = locator<NetworkStatus>().onReconnect.listen((_) => _resync());
    _onSession();
  }

  StreamSubscription<void>? _reconnect;

  /// Coming back to the app or getting the connection back: anything sent to me meanwhile has now reached
  /// my phone (so the sender sees two ticks), and open lists reload.
  void _resync() {
    if (_uid == null) return;
    refresh();
    _deliverAll();
    messageTick++;
    notificationTick++;
    notifyListeners();
  }

  void _deliverAll() => _client.rpc('mark_all_delivered').catchError((_) {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _resync();
  }

  final SupabaseClient _client;
  final SessionController _session;

  int unreadMessages = 0;
  int unreadNotifications = 0;

  /// Bumped on any message or notification change so open screens can refresh.
  int messageTick = 0;
  int notificationTick = 0;

  RealtimeChannel? _channel;
  String? _uid;
  Timer? _debounce;

  void _onSession() {
    final id = _session.user?.id;
    if (id == _uid) return;
    _uid = id;
    _teardown();
    if (id == null) {
      unreadMessages = 0;
      unreadNotifications = 0;
      notifyListeners();
      return;
    }
    refresh();
    _deliverAll();
    _channel = _client
        .channel('badges:$id')
        // A new message always updates its conversation row (last message time, preview, sender), so
        // watching MY conversations (two filtered subscriptions) tells me about every new message without
        // asking the server to check every message sent by everyone against every phone.
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversations',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'buyer_id', value: id),
          callback: _onConversation,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversations',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'seller_id', value: id),
          callback: _onConversation,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: id),
          callback: (_) {
            notificationTick++;
            _scheduleRefresh();
          },
        )
        .subscribe((status, _) {
      // A dropped connection that comes back: catch up on anything missed.
      if (status == RealtimeSubscribeStatus.subscribed && _wasSubscribed) _resync();
      _wasSubscribed = status == RealtimeSubscribeStatus.subscribed || _wasSubscribed;
    });
  }

  bool _wasSubscribed = false;

  void _onConversation(PostgresChangePayload payload) {
    messageTick++;
    final row = payload.newRecord;
    if (payload.eventType != PostgresChangeEvent.delete && row['last_sender_id'] != null && row['last_sender_id'] != _uid) {
      // Something sent to me reached my phone: the sender sees two ticks.
      _client.rpc('mark_messages', params: {'p_conv': row['id'], 'p_kind': 'delivered'}).catchError((_) {});
    }
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), refresh);
  }

  Future<void> refresh() async {
    if (_uid == null) return;
    try {
      final m = await _client.rpc('unread_message_count');
      final n = await _client.from('notifications').select('id').neq('type', 'message').isFilter('read_at', null).count(CountOption.exact);
      unreadMessages = (m as int?) ?? 0;
      unreadNotifications = n.count;
      notifyListeners();
    } catch (_) {/* keep the last known counts */}
  }

  void _teardown() {
    _wasSubscribed = false;
    final ch = _channel;
    _channel = null;
    if (ch != null) _client.removeChannel(ch);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _reconnect?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_onSession);
    _teardown();
    super.dispose();
  }
}
