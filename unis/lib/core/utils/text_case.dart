/// Capital letters for listing titles and people's names. ONE place, used when something is saved, so
/// "samsung galaxy s21 ultra" and "BRAND NEW LAPTOP" both end up as proper Title Case.
///
/// Title Case (each word starts with a capital) is used, not ALL CAPS: capitals everywhere are slower to read,
/// look like shouting and hide the shape of words. Brand spellings the person typed on purpose are kept
/// (iPhone, MacBook, PlayStation), and short acronyms stay capitals (HP, USB, LED, SSD, 4K).

const _smallWords = {'a', 'an', 'and', 'as', 'at', 'but', 'by', 'for', 'in', 'of', 'on', 'or', 'the', 'to', 'with', 'per'};

/// Words that are always written in capitals, even when typed in lower case.
const _acronyms = {
  'hp', 'usb', 'led', 'lcd', 'ssd', 'hdd', 'tv', 'pc', 'ram', 'cpu', 'gpu', 'hd', 'fhd', 'uhd', 'tws', 'lg', 'jbl',
  'dstv', 'gotv', 'mtn', 'tnm', 'airtel', 'wifi', 'usa', 'uk', 'ps4', 'ps5', 'ac', 'dc', 'hdmi', 'vga', 'atm', 'id',
};
const _acronymForms = {'airtel': 'Airtel', 'wifi': 'WiFi', 'tnm': 'TNM'};

/// Units written in capitals after a number: 32gb -> 32GB.
const _upperUnits = {'gb', 'tb', 'mb', 'kb', 'mp', 'hz', 'ghz', 'mhz', 'mah', 'rpm', 'ssd', 'hdd'};

/// Western "Mc" and "Mac" surnames that are written with a capital in the middle. A fixed list, not a rule:
/// Malawian surnames such as Mchenga, Mchiza and Mcheka also start with "Mc" and must NOT become McHenga.
const _knownSurnames = {
  'mcdonald': 'McDonald', 'mccarthy': 'McCarthy', 'mckenzie': 'McKenzie', 'mcgregor': 'McGregor',
  'mclaren': 'McLaren', 'mcdonnell': 'McDonnell', 'mcgrath': 'McGrath', 'mckay': 'McKay',
  'mcintosh': 'McIntosh', 'mcmillan': 'McMillan', 'mcneil': 'McNeil', 'mcqueen': 'McQueen',
  'mcadams': 'McAdams', 'mccartney': 'McCartney', 'mcallister': 'McAllister', 'mccormick': 'McCormick',
  'macdonald': 'MacDonald', 'macgregor': 'MacGregor', 'mackenzie': 'MacKenzie', 'macmillan': 'MacMillan',
  'maclaren': 'MacLaren', 'macarthur': 'MacArthur',
};

bool _hasLetter(String s) => RegExp(r'\p{L}', unicode: true).hasMatch(s);
bool _allUpper(String s) => _hasLetter(s) && s == s.toUpperCase() && s != s.toLowerCase();
bool _allLower(String s) => _hasLetter(s) && s == s.toLowerCase() && s != s.toUpperCase();

/// Capital first letter, rest lower case. Skips leading punctuation, so "(new)" becomes "(New)".
String _cap(String w) {
  final i = w.indexOf(RegExp(r'[\p{L}]', unicode: true));
  if (i < 0) return w;
  return '${w.substring(0, i)}${w[i].toUpperCase()}${w.substring(i + 1).toLowerCase()}';
}

/// Capitalises each hyphen part, and the letter after an apostrophe only for O'Brien and D'Souza (one letter
/// before the apostrophe), never for Mary's.
String _capWord(String w) {
  final parts = w.split('-');
  return parts.map((part) {
    final apos = part.indexOf("'");
    if (apos == 1 && part.length > 2) {
      return "${part[0].toUpperCase()}'${_cap(part.substring(2))}";
    }
    return _cap(part);
  }).join('-');
}

/// A listing title: "samsung galaxy s21 ultra 256gb" -> "Samsung Galaxy S21 Ultra 256GB".
String titleCase(String input) {
  final words = input.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '';
  // A title typed completely in capitals is shouting: only real acronyms keep their capitals.
  final shouting = _allUpper(words.join(' '));
  final out = <String>[];
  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    final lower = w.toLowerCase();
    // Strip trailing punctuation so "laptop," and "(new)" still match.
    final core = lower.replaceAll(RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true), '');
    if (_acronymForms.containsKey(core)) {
      out.add(lower.replaceFirst(core, _acronymForms[core]!));
    } else if (_acronyms.contains(core)) {
      out.add(lower.replaceFirst(core, core.toUpperCase()));
    } else if (RegExp(r'^\d').hasMatch(w)) {
      // 32gb -> 32GB, 4k -> 4K, 2nd -> 2nd.
      final m = RegExp(r'^(\d+(?:[.,]\d+)?)([A-Za-z]+)$').firstMatch(w);
      if (m != null) {
        final unit = m.group(2)!.toLowerCase();
        out.add('${m.group(1)}${_upperUnits.contains(unit) || unit == 'k' ? unit.toUpperCase() : (shouting ? unit : m.group(2)!)}');
      } else {
        out.add(w);
      }
    } else if (i > 0 && _smallWords.contains(core) && !_allUpper(w) || (i > 0 && shouting && _smallWords.contains(core))) {
      out.add(lower);
    } else if (_allLower(w) || shouting) {
      out.add(_capWord(w));
    } else if (_allUpper(w) && core.length > 4) {
      // A long word in capitals inside a normal title ("BRAND new") is shouting too.
      out.add(_capWord(w));
    } else {
      // Mixed case on purpose (iPhone, MacBook) or a short acronym (JBL, PS5): keep it.
      out.add(w);
    }
  }
  return out.join(' ');
}

/// A person's or business name: every word starts with a capital, no small words, brand spellings kept.
/// Known Western surnames get their inner capital (mcdonald -> McDonald); Malawian Mc- names do not (Mchenga).
/// "john banda" -> "John Banda", "MARY CHIRWA" -> "Mary Chirwa", "o'brien" -> "O'Brien", "McDonald" stays.
String properName(String input) {
  final words = input.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  return words.map((w) {
    if (!(_allLower(w) || _allUpper(w))) return w; // typed with mixed case on purpose: keep it
    return _knownSurnames[w.toLowerCase()] ?? _capWord(w);
  }).join(' ');
}
