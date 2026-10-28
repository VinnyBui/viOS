/// What a receipt says, as read from a photo. Amounts are whole cents.
class Receipt {
  const Receipt({
    this.merchant,
    this.items = const [],
    this.taxCents = 0,
    this.tipCents,
    this.totalCents,
    this.discountCents = 0,
    this.billDiscountCents = 0,
  });

  final String? merchant;

  /// Each at its price after any discount printed on the receipt.
  final List<ReceiptItem> items;
  final int taxCents;

  /// How much the receipt's discounts took off the items, all told.
  final int discountCents;

  /// A discount on the whole bill, kept out of the item prices so it can
  /// be seen and changed.
  final int billDiscountCents;

  /// A tip printed on the receipt, if there is one.
  final int? tipCents;

  /// The total printed on the receipt, tip included when it's printed.
  final int? totalCents;

  bool get isEmpty => items.isEmpty;

  /// Builds a receipt from the scanner's JSON. Anything malformed is
  /// dropped rather than trusted: a negative price, a blank name, a
  /// non-number.
  factory Receipt.fromJson(Map<String, Object?> json) {
    int? cents(Object? v) => switch (v) {
      final int n when n >= 0 && n <= maxCents => n,
      _ => null,
    };
    String? text(Object? v) => switch (v) {
      final String s when s.trim().isNotEmpty => s.trim(),
      _ => null,
    };
    final items = <ReceiptItem>[
      for (final raw in json['items'] is List ? json['items']! as List : [])
        if (raw is Map<String, Object?>)
          if ((text(raw['name']), cents(raw['price_cents'])) case (
            final name?,
            final price?,
          ))
            ReceiptItem(name: _clip(name), cents: price),
    ];
    return Receipt(
      merchant: switch (text(json['merchant'])) {
        final m? => _clip(m),
        null => null,
      },
      items: items,
      taxCents: cents(json['tax_cents']) ?? 0,
      tipCents: cents(json['tip_cents']),
      totalCents: cents(json['total_cents']),
      discountCents: cents(json['discount_cents']) ?? 0,
      billDiscountCents: cents(json['bill_discount_cents']) ?? 0,
    );
  }

  /// $99,999.99, the same cap as a typed entry.
  static const maxCents = 9999999;

  static String _clip(String s) => s.length > 80 ? s.substring(0, 80) : s;
}

class ReceiptItem {
  const ReceiptItem({required this.name, required this.cents});

  final String name;
  final int cents;
}
