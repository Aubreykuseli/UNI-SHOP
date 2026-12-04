import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Gives each app install a random id and tells the server which account uses it. The server hashes
/// it and treats accounts that share an install as linked (no chats, saves or reviews between them).
class DeviceRegistry {
  DeviceRegistry(this._client);
  final SupabaseClient _client;

  static const _key = 'device_install_id';

  Future<void> register() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString(_key);
      if (id == null || id.length < 16) {
        final r = Random.secure();
        id = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
        await prefs.setString(_key, id);
      }
      await _client.rpc('register_device', params: {'p_device': id});
    } catch (_) {
      // Best effort: the app works without it.
    }
  }
}
