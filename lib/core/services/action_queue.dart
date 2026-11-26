import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/errors.dart';

/// Safe actions that can wait for a connection: saving a listing, marking notifications
/// read, analytics events and chat text messages (sent with a client id, so a retry can never
/// double-post). Runs now when online; otherwise it is stored and sent when the phone reconnects.
class ActionQueue with WidgetsBindingObserver {
  ActionQueue(this._client, this._prefs) {
    WidgetsBinding.instance.addObserver(this);
    _sub = Connectivity().onConnectivityChanged.listen((r) {
      if (r.any((e) => e != ConnectivityResult.none)) flush();
    });
  }

  static const _key = 'action_queue';
  final SupabaseClient _client;
  final SharedPreferences _prefs;
  late final StreamSubscription<List<ConnectivityResult>> _sub;
  bool _flushing = false;

  /// Pending count, for tests and for showing a "will sync" hint.
  int get pending => _read().length;

  List<Map<String, dynamic>> _read() {
    final raw = _prefs.getString(_key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _write(List<Map<String, dynamic>> items) => _prefs.setString(_key, jsonEncode(items));

  /// Returns true if the action ran now, false if it was queued for later.
  Future<bool> run(String type, Map<String, dynamic> payload) async {
    try {
      await execute(type, payload);
      return true;
    } catch (e) {
      if (isNetworkError(e)) {
        final items = _read()
          ..add({'type': type, 'payload': payload, 'uid': _client.auth.currentUser?.id, 'at': DateTime.now().millisecondsSinceEpoch});
        await _write(items);
        return false;
      }
      rethrow;
    }
  }

  Future<void> execute(String type, Map<String, dynamic> p) async {
    switch (type) {
      case 'favorite':
        final uid = _client.auth.currentUser!.id;
        if (p['on'] == true) {
          await _client.from('favorites').upsert({'user_id': uid, 'listing_id': p['listing_id']}, ignoreDuplicates: true);
        } else {
          await _client.from('favorites').delete().eq('user_id', uid).eq('listing_id', p['listing_id'] as String);
        }
      case 'notif_read':
        await _client.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', p['id'] as String);
      case 'notif_read_all':
        await _client.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).isFilter('read_at', null);
      case 'message':
        try {
          await _client.from('messages').insert({
            'id': p['id'],
            'conversation_id': p['conversation_id'],
            'sender_id': _client.auth.currentUser!.id,
            'body': p['body'],
          });
        } on PostgrestException catch (e) {
          if (e.code != '23505') rethrow; // already delivered by an earlier attempt
        }
      case 'track':
        await _client.rpc('track_events', params: {'p_events': p['events']});
      default:
        break;
    }
  }

  Future<void> flush() async {
    if (_flushing) return;
    final uid = _client.auth.currentUser?.id;
    final weekAgo = DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch;
    var items = _read().where((a) => (a['at'] as int) > weekAgo).toList();
    if (items.isEmpty) return;
    _flushing = true;
    try {
      final remaining = <Map<String, dynamic>>[];
      var offline = false;
      for (final a in items) {
        final owner = a['uid'] as String?;
        if (offline || (owner != null && owner != uid)) {
          remaining.add(a);
          continue;
        }
        try {
          await execute(a['type'] as String, Map<String, dynamic>.from(a['payload'] as Map));
        } catch (e) {
          if (isNetworkError(e)) {
            offline = true;
            remaining.add(a);
          }
          // Any other error means the action can never succeed (for example a deleted listing). Drop it.
        }
      }
      await _write(remaining);
    } finally {
      _flushing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) flush();
  }

  void dispose() {
    _sub.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}
