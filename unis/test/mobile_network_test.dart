import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/utils/mobile_network.dart';

TextEditingValue _type(String text, [int? cursor]) {
  return const MalawiPhoneFormatter().formatEditUpdate(
    TextEditingValue.empty,
    TextEditingValue(text: text, selection: TextSelection.collapsed(offset: cursor ?? text.length)),
  );
}

void main() {
  group('network detection', () {
    test('Airtel from the first digits, in every format', () {
      for (final v in ['0', '09', '099', '0999', '0999 99', '0999 99 98', '0999 99 98 099', '98', '9', '0981 234 567', '+265 99', '+2659', '+265 0999', '265999', '00265 99', '(0999) 123-456', '+265 999 123 456']) {
        final expected = v == '0' ? null : MobileNetwork.airtel;
        expect(MalawiMobile.network(v), expected, reason: v);
      }
    });
    test('TNM from the first digits, in every format', () {
      for (final v in ['08', '088', '0888', '0888 12', '0889 123 456', '88', '8', '+265 88', '+265 0888', '265888', '00265 88', '+265 888 123 456']) {
        expect(MalawiMobile.network(v), MobileNetwork.tnm, reason: v);
      }
    });
    test('nothing detected while the prefix is still being typed or for other numbers', () {
      for (final v in ['', ' ', '+', '+2', '+26', '+265', '265', '00', '002', '0 ', '071 234 567', '012', '+254 712 345 678', '+44 7700 900123', '1234', 'abc', '09a9']) {
        expect(MalawiMobile.network(v), isNull, reason: v);
      }
    });
    test('operator names map to networks', () {
      expect(MobileNetwork.airtel.label, 'Airtel Money');
      expect(MobileNetwork.tnm.label, 'TNM Mpamba');
    });
  });

  group('formatter', () {
    test('groups local numbers as 4 3 3', () {
      expect(_type('0999123456').text, '0999 123 456');
      expect(_type('0999').text, '0999');
      expect(_type('09991').text, '0999 1');
    });
    test('groups international numbers after the plus', () {
      expect(_type('+265999123456').text, '+265 999 123 456');
      expect(_type('+').text, '+');
    });
    test('groups numbers without the leading zero as 3 3 3', () {
      expect(_type('999123456').text, '999 123 456');
    });
    test('drops letters and stops at 14 digits', () {
      expect(_type('09a99').text, '0999');
      expect(_type('09991234567890123').text.replaceAll(' ', '').length, 14);
    });
    test('cursor stays beside the digit being edited', () {
      final v = _type('0999 1234 56', 9); // after "0999 1234" (8 digits)
      expect(v.text, '0999 123 456');
      expect(v.selection.baseOffset, 10); // right after the 8th digit
    });
    test('format helper for stored numbers', () {
      expect(MalawiMobile.format('+265999123456'), '+265 999 123 456');
      expect(MalawiMobile.format(null), '');
    });
  });
}
