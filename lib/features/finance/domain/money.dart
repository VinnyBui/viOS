/// Amounts are whole cents so sums never drift.
///
/// Negative amounts use a true minus sign (−), which lines up with the
/// tabular digits; [signed] adds a + to positive amounts.
String formatMoney(int cents, {bool signed = false}) {
  final abs = cents.abs();
  final dollars = abs ~/ 100;
  final rest = (abs % 100).toString().padLeft(2, '0');
  final grouped = dollars.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final sign = cents < 0
      ? '−'
      : signed && cents > 0
      ? '+'
      : '';
  return '$sign\$$grouped.$rest';
}

/// [cents] to the nearest dollar, for the figures that sum up many entries.
String formatDollars(int cents) {
  final full = formatMoney((cents / 100).round() * 100);
  return full.substring(0, full.length - 3);
}

/// Cents from a typed amount such as `1,234.5` or `$20`; null when it isn't
/// one, has more than two decimals, or is above $99,999.99.
int? parseMoney(String text) {
  final clean = text.trim().replaceAll(RegExp(r'[\$,\s]'), '');
  final match = RegExp(r'^(\d*)(?:\.(\d{0,2}))?$').firstMatch(clean);
  if (match == null || clean.isEmpty || clean == '.') return null;
  final whole = match[1]!;
  if (whole.length > 5) return null;
  return int.parse(whole.isEmpty ? '0' : whole) * 100 +
      int.parse((match[2] ?? '').padRight(2, '0'));
}

/// Cents as they'd be typed back in: `20` or `262.27`, no symbol or commas.
String moneyInput(int cents) => cents % 100 == 0
    ? '${cents ~/ 100}'
    : '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';
