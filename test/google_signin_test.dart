import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uni_shop/core/utils/errors.dart';

void main() {
  group('Google sign in messages', () {
    test('an email that already has a password account says so', () {
      final m = friendlyMessage(const AuthException('Identity is already linked', code: 'identity_already_exists'));
      expect(m, contains('already has an account'));
    });

    test('a cancelled Google page is not shown as a failure', () {
      final m = friendlyMessage(const AuthException('error=access_denied', code: 'bad_oauth_callback'));
      expect(m.toLowerCase(), contains('cancelled'));
    });

    test('provider switched off in Supabase points to email', () {
      final m = friendlyMessage(const AuthException('Unsupported provider: provider is not enabled', code: 'provider_disabled'));
      expect(m, contains('email'));
    });

    test('no raw server text leaks to the person', () {
      final m = friendlyMessage(const AuthException('some internal stack detail xyz', code: 'unexpected_failure'));
      expect(m.contains('xyz'), isFalse);
    });
  });
}
