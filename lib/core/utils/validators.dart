abstract final class Validators {
  static final RegExp _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
  static final RegExp _username = RegExp(r'^[a-z0-9_]{3,20}$');
  static final RegExp _name = RegExp(r"^[\p{L}][\p{L} .'\-]{1,59}$", unicode: true);
  static final RegExp _phone = RegExp(r'^(?:\+265|265|0)?([89]\d{8})$');

  static String? required(String? v, [String label = 'This field']) =>
      (v == null || v.trim().isEmpty) ? '$label is required.' : null;

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return 'Enter your email address.';
    return _email.hasMatch(v.trim()) ? null : 'Enter a valid email address.';
  }

  static String? fullName(String? v) {
    if (v == null || v.trim().isEmpty) return 'Enter your full name.';
    return _name.hasMatch(v.trim()) ? null : 'Use letters only, 2 to 60 characters.';
  }

  static String? username(String? v) {
    if (v == null || v.trim().isEmpty) return 'Choose a username.';
    return _username.hasMatch(v.trim().toLowerCase())
        ? null
        : 'Use 3 to 20 letters, numbers or underscores.';
  }

  /// Malawian mobile numbers. Accepts 0888123456, 888123456, +265888123456.
  static String? phone(String? v) {
    if (v == null || v.trim().isEmpty) return 'Enter your phone number.';
    return normalizePhone(v) == null ? 'Enter a valid Malawian number, for example 0888 123 456.' : null;
  }

  static String? normalizePhone(String? v) {
    if (v == null) return null;
    final cleaned = v.replaceAll(RegExp(r'[\s\-().]'), '');
    final m = _phone.firstMatch(cleaned);
    return m == null ? null : '+265${m.group(1)}';
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Create a password.';
    if (v.length < 8) return 'Use at least 8 characters.';
    if (v.length > 72) return 'Use 72 characters or fewer.';
    if (!RegExp('[a-z]').hasMatch(v)) return 'Add a lowercase letter.';
    if (!RegExp('[A-Z]').hasMatch(v)) return 'Add an uppercase letter.';
    if (!RegExp('[0-9]').hasMatch(v)) return 'Add a number.';
    return null;
  }

  /// 0 (empty) to 4 (strong).
  static int passwordStrength(String v) {
    if (v.isEmpty) return 0;
    var score = 0;
    if (v.length >= 8) score++;
    if (v.length >= 12) score++;
    if (RegExp('[a-z]').hasMatch(v) && RegExp('[A-Z]').hasMatch(v) && RegExp('[0-9]').hasMatch(v)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(v)) score++;
    return score.clamp(1, 4);
  }

  static String? confirmPassword(String? v, String original) {
    if (v == null || v.isEmpty) return 'Re-enter your password.';
    return v == original ? null : 'Passwords do not match.';
  }

  static String? bio(String? v) => (v != null && v.length > 300) ? 'Keep your bio under 300 characters.' : null;
}
