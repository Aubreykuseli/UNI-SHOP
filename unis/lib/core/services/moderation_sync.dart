import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/moderation.dart';

/// Keeps the on-device filter in step with the server's maintained word list.
/// Cached terms load instantly; a refresh runs in the background (at most daily).
class ModerationSync {
  ModerationSync(this._client, this._prefs);
  final SupabaseClient _client;
  final SharedPreferences _prefs;

  static const _key = 'moderation_terms';
  static const _stamp = 'moderation_terms_at';

  void loadCached() {
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    try {
      _apply(jsonDecode(raw) as List);
    } catch (_) {/* ignore a corrupt cache */}
  }

  Future<void> refreshIfStale() async {
    final at = _prefs.getInt(_stamp) ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - at < const Duration(hours: 24).inMilliseconds) return;
    try {
      final res = await _client.functions.invoke('moderate-text', body: {'action': 'terms'});
      final terms = (res.data is Map ? res.data['terms'] : null) as List?;
      if (terms == null) return;
      _apply(terms);
      await _prefs.setString(_key, jsonEncode(terms));
      await _prefs.setInt(_stamp, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {/* the built-in list still protects; try again next launch */}
  }

  void _apply(List terms) {
    Moderation.addRemoteTerms([
      for (final t in terms) (term: (t['term'] as String), strict: t['match_type'] == 'strict'),
    ]);
  }
}
