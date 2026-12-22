/// A place from a past entry, and whether a wallet notification added it.
typedef KnownMerchant = ({String location, bool fromWallet});

// The separator is required, so "SP Coffee" and "Square One" are left alone.
final _processor = RegExp(
  r'^(?:(?:SQU?|TST|SP|PY|PP|PAYPAL|PYPL|CLV|TOAST|SUMUP)\s*\*|TST-)\s*',
  caseSensitive: false,
);

// Seen in "SQ *CH-SEVEN LEAVES". Any two letters would eat "IN-N-OUT".
final _squareCode = RegExp(r'^CH-\s*', caseSensitive: false);

final _storeNumber = RegExp(
  r'(?:[\s,-]+(?:store|str)\s*#?\s*\d+|[\s,-]*#\s*\d+)$',
  caseSensitive: false,
);

final _lowercase = RegExp(r'\p{Ll}', unicode: true);
final _word = RegExp(r"[\p{L}\p{N}'’]+", unicode: true);
final _startsWithDigit = RegExp(r'^\p{N}', unicode: true);
final _vowel = RegExp('[aeiouyàáâäèéêëìíîïòóôöùúûü]');

String cleanMerchant(String raw) {
  final input = raw.trim();
  var name = input;
  var processed = false;
  while (_processor.hasMatch(name)) {
    name = name.replaceFirst(_processor, '');
    processed = true;
  }
  if (processed) name = name.replaceFirst(_squareCode, '');
  while (_storeNumber.hasMatch(name)) {
    name = name.replaceFirst(_storeNumber, '');
  }
  name = name.trim();
  if (name.isEmpty) return input;
  return _lowercase.hasMatch(name) ? name : _titleCase(name);
}

String _titleCase(String s) => s.replaceAllMapped(_word, (m) {
  final word = m[0]!;
  final lower = word.toLowerCase();
  if (!_startsWithDigit.hasMatch(word) && !_vowel.hasMatch(lower)) return word;
  final title = lower[0].toUpperCase() + lower.substring(1);
  if (title.length > 2 && (title[1] == "'" || title[1] == '’')) {
    return title.substring(0, 2) + title[2].toUpperCase() + title.substring(3);
  }
  return title;
});

const _generic = {
  'cafe',
  'café',
  'coffee',
  'restaurant',
  'kitchen',
  'grill',
  'shop',
  'store',
  'bakery',
  'tea',
  'inc',
  'llc',
  'co',
  'company',
};

// Store numbers run long; short ones are part of a name ("Pier 39").
final _storeCode = RegExp(r'^\d{3,}$');

bool _isGeneric(String token) =>
    _generic.contains(token) || _storeCode.hasMatch(token);

const _numberWords = {
  'one': '1',
  'two': '2',
  'three': '3',
  'four': '4',
  'five': '5',
  'six': '6',
  'seven': '7',
  'eight': '8',
  'nine': '9',
  'ten': '10',
};

List<String> _tokens(String name) =>
    cleanMerchant(name)
        .toLowerCase()
        .replaceAll(RegExp("['’‘`]"), '')
        .split(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true))
        .where((t) => t.isNotEmpty)
        .map((t) => _numberWords[t] ?? t)
        .toList();

bool _samePlace(List<String> a, List<String> b) {
  final (short, long) = a.length <= b.length ? (a, b) : (b, a);
  if (short.isEmpty) return false;
  for (var i = 0; i < short.length; i++) {
    if (short[i] != long[i]) return false;
  }
  if (short.length == long.length) return true;
  return !short.every(_isGeneric) && long.skip(short.length).every(_isGeneric);
}

/// [known] is newest first. Hand-typed names win over wallet ones, then the
/// most used, then the newest.
String? matchKnownMerchant(String cleaned, List<KnownMerchant> known) {
  final wanted = _tokens(cleaned);
  final matches = <String, ({bool typed, int uses})>{};
  for (final entry in known) {
    if (!_samePlace(wanted, _tokens(entry.location))) continue;
    // Old wallet entries may still be raw.
    final name = entry.fromWallet
        ? cleanMerchant(entry.location)
        : entry.location.trim();
    final seen = matches[name];
    matches[name] = (
      typed: (seen?.typed ?? false) || !entry.fromWallet,
      uses: (seen?.uses ?? 0) + 1,
    );
  }

  String? best;
  for (final MapEntry(key: name, value: m) in matches.entries) {
    final top = matches[best];
    if (top == null ||
        (m.typed && !top.typed) ||
        (m.typed == top.typed && m.uses > top.uses)) {
      best = name;
    }
  }
  return best;
}
