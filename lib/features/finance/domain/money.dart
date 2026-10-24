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
