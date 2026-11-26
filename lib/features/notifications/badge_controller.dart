import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/session/session_controller.dart';

/// Unread counts for the Messages tab and the notification bell, kept live with
/// Supabase Realtime. Also marks incoming messages as delivered.
class BadgeController extends ChangeNotifier {
  BadgeController(this._client, this._session) {
    _session.addListener(_onSession);
    _onSession();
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
    _channel = _client
        .channel('badges:$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          callback: (payload) {
            messageTick++;
            if (payload.eventType == PostgresChangeEvent.insert) {
              final row = payload.newRecord;
              if (row['sender_id'] != id) {
                _client.rpc('mark_messages', params: {'p_conv': row['conversation_id'], 'p_kind': 'delivered'}).catchError((_) {});
              }
            }
            _scheduleRefresh();
          },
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
        .subscribe();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), refresh);
  }

  Future<void> refresh() async {
    if (_uid == null) return;
    try {
      final m = await _client.rpc('unread_message_count');
      final n = await _client.from('notifications').select('id').isFilter('read_at', null).count(CountOption.exact);
      unreadMessages = (m as int?) ?? 0;
      unreadNotifications = n.count;
      notifyListeners();
    } catch (_) {/* keep the last known counts */}
  }

  void _teardown() {
    final ch = _channel;
    _channel = null;
    if (ch != null) _client.removeChannel(ch);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _session.removeListener(_onSession);
    _teardown();
    super.dispose();
  }
}
