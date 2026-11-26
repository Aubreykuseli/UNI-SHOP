import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Small JSON cache for the first page of key screens so they open without a connection.
/// Entries whose key starts with `u:` belong to a signed-in person and are wiped on sign out.
class OfflineCache {
  OfflineCache(this._prefs, this._client);
  final SharedPreferences _prefs;
  final SupabaseClient _client;

  static const _prefix = 'cache:';

  String userKey(String key) => 'u:${_client.auth.currentUser?.id ?? 'guest'}:$key';

  Future<void> put(String key, Object json) =>
      _prefs.setString('$_prefix$key', jsonEncode({'t': DateTime.now().millisecondsSinceEpoch, 'd': json}));

  List<Map<String, dynamic>>? list(String key) {
    final raw = _prefs.getString('$_prefix$key');
    if (raw == null) return null;
    try {
      final d = (jsonDecode(raw) as Map)['d'] as List;
      return d.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> clearUserData() async {
    for (final k in _prefs.getKeys().where((k) => k.startsWith('${_prefix}u:')).toList()) {
      await _prefs.remove(k);
    }
  }
}
