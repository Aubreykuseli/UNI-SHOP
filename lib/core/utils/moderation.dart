/// Client side content filter. The same rules run on the server in
/// public.text_is_clean() (see migrations), so this is never the only check.
///
/// Layers: lowercase, leetspeak mapping, symbol stripping, repeated character
/// squeezing, spaced-out letters, an exact word list and a substring list for
/// long distinctive terms. English and Chichewa terms are supported; extend the
/// sets below and the blocked_terms seed together.
abstract final class Moderation {
  static final Set<String> _extraExact = {};
  static final Set<String> _extraStrict = {};

  /// Adds terms from the server's maintained list (see the moderate-text function).
  static void addRemoteTerms(Iterable<({String term, bool strict})> terms) {
    for (final t in terms) {
      (t.strict ? _extraStrict : _extraExact).add(t.term.toLowerCase());
    }
  }

  static const Map<String, String> _leet = {
    '0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's', '7': 't', '8': 'b',
    '@': 'a', r'$': 's', '!': 'i', '+': 't',
  };

  /// Matched as whole words after normalisation.
  static const Set<String> exactTerms = {
    // English
    'fuck', 'fucker', 'fucking', 'shit', 'shitty', 'shithead', 'bitch', 'bastard', 'asshole',
    'ass', 'dick', 'dickhead', 'pussy', 'cunt', 'slut', 'whore', 'porn', 'nude', 'nudes',
    'rape', 'rapist', 'nigger', 'nigga', 'faggot',
    // Illegal items and services
    'cocaine', 'heroin', 'chamba', 'meth',
    // Chichewa and local vulgar terms
    'kuma', 'mbolo', 'hule', 'malaya', 'chitosi',
  };

  /// Matched anywhere in the squeezed text. Only long, distinctive terms.
  static const Set<String> strictTerms = {'fuck', 'nigger', 'nigga', 'faggot'};

  static bool isFlagged(String? input) {
    if (input == null || input.trim().isEmpty) return false;

    final tokens = input
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9@$!+]+'))
        .where((t) => t.isNotEmpty)
        .map(_mapToken)
        .toList();

    // Terms of 4+ letters also match when characters are stretched ("fuuuck").
    // Shorter terms such as "ass" only match exactly, so "as" is never flagged.
    final exactAll = {...exactTerms, ..._extraExact};
    final stretched = exactAll.where((t) => t.length >= 4).map(_squeeze).toSet();
    bool matchesWord(String w) => exactAll.contains(w) || stretched.contains(_squeeze(w));
    final strict = {...strictTerms, ..._extraStrict}.map(_squeeze).toList();

    // Whole word matches.
    for (final t in tokens) {
      if (matchesWord(t)) return true;
    }

    // Spaced out letters: "f u c k" or "f.u.c.k".
    var run = '';
    for (final t in [...tokens, '']) {
      if (t.length == 1) {
        run += t;
        continue;
      }
      if (run.length >= 3 && matchesWord(run)) return true;
      run = '';
    }

    // Long terms hidden inside other text: "fuckyou".
    final joinedAll = _squeeze(tokens.join());
    for (final s in strict) {
      if (joinedAll.contains(s)) return true;
    }
    return false;
  }

  static String _mapToken(String token) {
    // Pure numbers and symbols (prices, model numbers) are never mapped.
    if (!RegExp('[a-z]').hasMatch(token)) return token;
    final b = StringBuffer();
    for (final ch in token.split('')) {
      b.write(_leet[ch] ?? ch);
    }
    return b.toString();
  }

  static String _squeeze(String s) => s.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);

  static const String message = 'This text has language that is not allowed. Edit it to continue.';
}
