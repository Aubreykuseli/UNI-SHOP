import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/utils/validators.dart';

void main() {
  group('phone', () {
    test('normalises Malawian formats to E.164', () {
      expect(Validators.normalizePhone('0888 123 456'), '+265888123456');
      expect(Validators.normalizePhone('+265 991 234 567'), '+265991234567');
      expect(Validators.normalizePhone('888123456'), '+265888123456');
      expect(Validators.normalizePhone('265888123456'), '+265888123456');
      expect(Validators.normalizePhone('+265 0888 123 456'), '+265888123456');
      expect(Validators.normalizePhone('00265 999 123 456'), '+265999123456');
      expect(Validators.normalizePhone('(0999) 123-456'), '+265999123456');
    });
    test('rejects invalid numbers', () {
      expect(Validators.normalizePhone('0123456'), isNull);
      expect(Validators.phone('abc'), isNotNull);
      expect(Validators.phone('0888123456'), isNull);
      expect(Validators.normalizePhone('+254712345678'), isNull);
      expect(Validators.normalizePhone('09991234'), isNull);
      expect(Validators.normalizePhone('0999 123 456 7'), isNull);
    });
  });

  group('password', () {
    test('enforces rules', () {
      // No composition rules: only an empty password is blocked, and with no message.
      expect(Validators.password(''), '');
      expect(Validators.password('short'), isNull);
      expect(Validators.password('alllowercase'), isNull);
      expect(Validators.password('Good1234'), isNull);
    });
    test('strength grows with variety and length', () {
      expect(Validators.passwordStrength(''), 0);
      expect(Validators.passwordStrength('abc'), 1);
      expect(Validators.passwordStrength('Good1234'), lessThan(Validators.passwordStrength('Good1234!LongerOne')));
    });
    test('confirm must match', () {
      expect(Validators.confirmPassword('a', 'b'), isNotNull);
      expect(Validators.confirmPassword('same', 'same'), isNull);
    });
  });

  group('identity fields', () {
    test('username', () {
      expect(Validators.username('ab'), isNotNull);
      expect(Validators.username('Good_Name1'), isNull);
      expect(Validators.username('bad name'), isNotNull);
    });
    test('email', () {
      expect(Validators.email('x@y'), isNotNull);
      expect(Validators.email('student@must.ac.mw'), isNull);
    });
    test('full name allows apostrophes and hyphens', () {
      expect(Validators.fullName("Chikondi O'Brien-Banda"), isNull);
      expect(Validators.fullName('A'), isNotNull);
    });
  });
}
