/// What's been typed on the amount keypad, as the owner typed it.
///
/// Digits and at most one decimal point, never more than two decimals,
/// and never above [maxCents]. Keys that would break those are ignored.
class AmountEntry {
  const AmountEntry([this.text = '']);

  /// The raw keys, e.g. `18.4` while typing $18.40.
  final String text;

  /// $99,999.99: past this it's a typo, not a purchase.
  static const maxCents = 9999999;

  bool get isEmpty => text.isEmpty;

  int get cents {
    if (text.isEmpty) return 0;
    final [whole, ...rest] = text.split('.');
    final fraction = rest.isEmpty ? '' : rest.single;
    return int.parse(whole.isEmpty ? '0' : whole) * 100 +
        int.parse(fraction.padRight(2, '0'));
  }

  /// [key] is `0`–`9` or `.`.
  AmountEntry press(String key) {
    final String next;
    if (key == '.') {
      if (text.contains('.')) return this;
      next = text.isEmpty ? '0.' : '$text.';
    } else {
      final dot = text.indexOf('.');
      if (dot >= 0 && text.length - dot > 2) return this;
      // No leading zeros: "0" then "5" is "5", not "05".
      next = text == '0' ? key : '$text$key';
    }
    final candidate = AmountEntry(next);
    return candidate.cents > maxCents ? this : candidate;
  }

  AmountEntry backspace() => text.isEmpty
      ? this
      : AmountEntry(text == '0.' ? '' : text.substring(0, text.length - 1));

  /// The amount as it's being typed, with thousands grouped: `1,234.5`.
  /// Empty shows `0`.
  String get display {
    if (text.isEmpty) return '0';
    final dot = text.indexOf('.');
    final whole = dot < 0 ? text : text.substring(0, dot);
    final grouped = whole.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return dot < 0 ? grouped : '$grouped${text.substring(dot)}';
  }
}
