import '../domain/finance_month.dart';

const entryColumns =
    'id, category_id, amount_cents, occurred_on, note, location, '
    'created_at, wallet_key, category_guessed, repeating_id, '
    'split_bill_id, receipt_items(line_no, name, cents, my_cents)';

Transaction transactionFromRow(Map<String, dynamic> row) => Transaction(
  id: row['id'] as String,
  categoryId: row['category_id'] as String,
  amountCents: (row['amount_cents'] as num).toInt(),
  date: DateTime.parse(row['occurred_on'] as String),
  note: row['note'] as String? ?? '',
  location: row['location'] as String?,
  walletKey: row['wallet_key'] as String?,
  categoryGuessed: row['category_guessed'] as bool? ?? false,
  repeatingId: row['repeating_id'] as String?,
  splitBillId: row['split_bill_id'] as String?,
  items: _items(row['receipt_items']),
  createdAt: switch (row['created_at']) {
    final String at => DateTime.parse(at),
    _ => null,
  },
);

List<ReceiptLine> _items(Object? rows) {
  final sorted = [...(rows as List? ?? const []).cast<Map<String, dynamic>>()]
    ..sort((a, b) => (a['line_no'] as num).compareTo(b['line_no'] as num));
  return [
    for (final row in sorted)
      ReceiptLine(
        name: row['name'] as String,
        cents: (row['cents'] as num).toInt(),
        myCents: (row['my_cents'] as num?)?.toInt(),
      ),
  ];
}
