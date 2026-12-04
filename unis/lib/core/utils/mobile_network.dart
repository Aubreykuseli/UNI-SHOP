import 'package:flutter/services.dart';

/// Mobile money networks in Malawi.
enum MobileNetwork {
  airtel('Airtel Money'),
  tnm('TNM Mpamba');

  const MobileNetwork(this.label);
  final String label;
}

/// Reads Malawian mobile numbers typed in any common way: 0999 123 456, 999123456, 265999123456,
/// +265 999 123 456, +265 0999 123 456, 00265 999 123 456, (0999) 123-456.
abstract final class MalawiMobile {
  static final RegExp _allowed = RegExp(r'^[0-9+\s\-().]*$');

  /// The digits after the country code and the leading 0, as typed so far. Empty while the
  /// prefix is still being typed. Null when the number is clearly not a Malawian number.
  static String? nationalDigits(String? input) {
    if (input == null) return '';
    if (!_allowed.hasMatch(input)) return null;
    final plus = input.trimLeft().startsWith('+');
    final d = input.replaceAll(RegExp(r'\D'), '');
    if (d.isEmpty) return '';
    if (d.startsWith('00')) return _afterCountry(d.substring(2));
    if (d.startsWith('0')) return d.substring(1);
    if (plus || d.startsWith('2')) return _afterCountry(d);
    return d;
  }

  static String? _afterCountry(String d) {
    if (d.isEmpty) return '';
    var rest = d;
    if (rest.startsWith('265')) {
      rest = rest.substring(3);
    } else if ('265'.startsWith(rest)) {
      return ''; // still typing the country code
    } else {
      return null; // another country
    }
    if (rest.startsWith('0')) rest = rest.substring(1); // +265 0999...
    return rest;
  }

  /// Detects the network from the first digits: 09x is Airtel, 08x is TNM. Works from the first
  /// digit typed, so the right provider lights up while the person is still typing.
  static MobileNetwork? network(String? input) {
    final n = nationalDigits(input);
    if (n == null || n.isEmpty) return null;
    if (n.length >= 2 && n[1] != '8' && n[1] != '9') return null;
    return switch (n[0]) {
      '9' => MobileNetwork.airtel,
      '8' => MobileNetwork.tnm,
      _ => null,
    };
  }

  /// Display form with spaces: 0999 123 456 or +265 999 123 456.
  static String format(String? input) => MalawiPhoneFormatter.formatText(input ?? '');
}

/// Keeps only digits and a leading +, and groups them as the person types. The cursor stays
/// next to the digit being edited, also when pasting or deleting in the middle.
class MalawiPhoneFormatter extends TextInputFormatter {
  const MalawiPhoneFormatter();

  static const _maxDigits = 14;

  static List<int> _sizes(String d, bool plus) {
    if (plus || d.startsWith('2')) return const [3, 3, 3, 3, 3];
    if (d.startsWith('00')) return const [5, 3, 3, 3];
    if (d.startsWith('0')) return const [4, 3, 3, 3];
    return const [3, 3, 3, 3];
  }

  static String _group(String d, bool plus) {
    final sizes = _sizes(d, plus);
    final parts = <String>[];
    var i = 0;
    for (final s in sizes) {
      if (i >= d.length) break;
      parts.add(d.substring(i, i + s > d.length ? d.length : i + s));
      i += s;
    }
    return parts.join(' ');
  }

  static String formatText(String text) {
    final plus = text.trimLeft().startsWith('+');
    var d = text.replaceAll(RegExp(r'\D'), '');
    if (d.length > _maxDigits) d = d.substring(0, _maxDigits);
    return '${plus ? '+' : ''}${_group(d, plus)}';
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    final formatted = formatText(text);
    final base = newValue.selection.baseOffset;
    if (base < 0 || base > text.length) {
      return TextEditingValue(text: formatted, selection: TextSelection.collapsed(offset: formatted.length));
    }
    final digitsBefore = text.substring(0, base).replaceAll(RegExp(r'\D'), '').length;
    var pos = formatted.startsWith('+') ? 1 : 0;
    var seen = 0;
    while (pos < formatted.length && seen < digitsBefore) {
      if (RegExp(r'\d').hasMatch(formatted[pos])) seen++;
      pos++;
    }
    return TextEditingValue(text: formatted, selection: TextSelection.collapsed(offset: pos));
  }
}
