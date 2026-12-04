import 'package:shared_preferences/shared_preferences.dart';

/// How the person last signed in, kept on this device only, so the sign in screen can offer "Continue as Amina".
/// It holds a first name, a method and (for email sign in only) the address. It never holds a password or a token.
class LastSignIn {
  const LastSignIn({required this.method, required this.name, this.email, this.avatarPath});

  /// `email`, `google` or `facebook`.
  final String method;
  final String name;
  final String? email;

  /// Storage path of the profile photo, so the shortcut can show it (initials are shown when there is none).
  final String? avatarPath;

  String get firstName {
    final n = name.trim();
    return n.isEmpty ? '' : n.split(RegExp(r'\s+')).first;
  }

  String get methodLabel => switch (method) {
        'google' => 'Google',
        'facebook' => 'Facebook',
        _ => 'email',
      };

  static const _kMethod = 'last_signin.method';
  static const _kName = 'last_signin.name';
  static const _kEmail = 'last_signin.email';
  static const _kAvatar = 'last_signin.avatar';

  static Future<LastSignIn?> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final method = prefs.getString(_kMethod);
      final name = prefs.getString(_kName);
      if (method == null || name == null || name.trim().isEmpty) return null;
      // Facebook sign in no longer exists, so there is nothing to continue with.
      if (method == 'facebook') return null;
      return LastSignIn(method: method, name: name, email: prefs.getString(_kEmail), avatarPath: prefs.getString(_kAvatar));
    } catch (_) {
      return null;
    }
  }

  static Future<void> save({required String method, required String name, String? email, String? avatarPath}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kMethod, method);
      await prefs.setString(_kName, name);
      if (avatarPath != null && avatarPath.isNotEmpty) {
        await prefs.setString(_kAvatar, avatarPath);
      } else {
        await prefs.remove(_kAvatar);
      }
      if (method == 'email' && email != null) {
        await prefs.setString(_kEmail, email);
      } else {
        await prefs.remove(_kEmail);
      }
    } catch (_) {/* a shortcut is a nicety; never block sign in */}
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kMethod);
      await prefs.remove(_kName);
      await prefs.remove(_kEmail);
      await prefs.remove(_kAvatar);
    } catch (_) {}
  }
}

/// Whether the first-launch intro has been shown on this device.
abstract final class IntroSeen {
  static const _key = 'intro_seen_v1';

  static Future<bool> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) ?? false;
    } catch (_) {
      return true; // if storage fails, never trap the person behind the intro
    }
  }

  static Future<void> mark() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, true);
    } catch (_) {}
  }
}
