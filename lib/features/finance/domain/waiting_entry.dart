import 'finance_month.dart';

/// An entry kept on the phone until the server confirms it.
class WaitingEntry {
  const WaitingEntry({
    required this.transaction,
    this.everyMonth = false,
    this.tried = false,
    this.late = false,
    this.refused,
    this.deleted = false,
  });

  factory WaitingEntry.fromJson(Map<String, Object?> json) => WaitingEntry(
    transaction: transactionFromJson(_map(json['transaction'])),
    everyMonth: json['everyMonth'] as bool? ?? false,
    tried: json['tried'] as bool? ?? false,
    late: json['late'] as bool? ?? false,
    refused: json['refused'] as String?,
    deleted: json['deleted'] as bool? ?? false,
  );

  final Transaction transaction;
  final bool everyMonth;

  /// A send was started, so the server may have it.
  final bool tried;

  /// Show the waiting mark: it didn't go at once.
  final bool late;

  /// Why the server refused it for good, or null.
  final String? refused;

  /// Deleted on the phone; still to be deleted on the server.
  final bool deleted;

  String get id => transaction.id;

  /// [refused] takes a function so it can be cleared to null.
  WaitingEntry copyWith({
    Transaction? transaction,
    bool? tried,
    bool? late,
    String? Function()? refused,
    bool? deleted,
  }) => WaitingEntry(
    transaction: transaction ?? this.transaction,
    everyMonth: everyMonth,
    tried: tried ?? this.tried,
    late: late ?? this.late,
    refused: refused == null ? this.refused : refused(),
    deleted: deleted ?? this.deleted,
  );

  Map<String, Object?> toJson() => {
    'transaction': transactionToJson(transaction),
    'everyMonth': everyMonth,
    'tried': tried,
    'late': late,
    'refused': refused,
    'deleted': deleted,
  };
}

Map<String, Object?> transactionToJson(Transaction t) => {
  'id': t.id,
  'category': t.categoryId,
  'amount': t.amountCents,
  'date': _date(t.date),
  'note': t.note,
  'location': t.location,
  'createdAt': t.createdAt?.toUtc().toIso8601String(),
  'walletKey': t.walletKey,
  'guessed': t.categoryGuessed,
  'repeating': t.repeatingId,
  'splitBill': t.splitBillId,
  'items': [
    for (final i in t.items)
      {'name': i.name, 'cents': i.cents, 'myCents': i.myCents},
  ],
};

Transaction transactionFromJson(Map<String, Object?> json) => Transaction(
  id: json['id'] as String,
  categoryId: json['category'] as String,
  amountCents: json['amount'] as int,
  date: DateTime.parse(json['date'] as String),
  note: json['note'] as String? ?? '',
  location: json['location'] as String?,
  createdAt: switch (json['createdAt']) {
    final String at => DateTime.parse(at),
    _ => null,
  },
  walletKey: json['walletKey'] as String?,
  categoryGuessed: json['guessed'] as bool? ?? false,
  repeatingId: json['repeating'] as String?,
  splitBillId: json['splitBill'] as String?,
  items: [
    for (final i in _list(json['items']))
      ReceiptLine(
        name: i['name'] as String,
        cents: i['cents'] as int,
        myCents: i['myCents'] as int?,
      ),
  ],
);

Map<String, Object?> monthToJson(FinanceMonth m) => {
  'month': _date(m.month),
  'categories': [for (final c in m.categories) _categoryToJson(c)],
  'income': [for (final c in m.incomeCandidates) _categoryToJson(c)],
  'transactions': [for (final t in m.transactions) transactionToJson(t)],
  'repeating': [
    for (final r in m.repeating)
      {
        'id': r.id,
        'category': r.categoryId,
        'amount': r.amountCents,
        'note': r.note,
        'location': r.location,
        'day': r.dayOfMonth,
        'starts': _date(r.startsMonth),
      },
  ],
};

FinanceMonth monthFromJson(
  Map<String, Object?> json, {
  bool fromPhone = false,
}) => FinanceMonth(
  month: DateTime.parse(json['month'] as String),
  categories: [for (final c in _list(json['categories'])) _category(c)],
  unplannedIncome: [for (final c in _list(json['income'])) _category(c)],
  transactions: [
    for (final t in _list(json['transactions'])) transactionFromJson(t),
  ],
  repeating: [
    for (final r in _list(json['repeating']))
      RepeatingEntry(
        id: r['id'] as String,
        categoryId: r['category'] as String,
        amountCents: r['amount'] as int,
        note: r['note'] as String? ?? '',
        location: r['location'] as String?,
        dayOfMonth: r['day'] as int,
        startsMonth: DateTime.parse(r['starts'] as String),
      ),
  ],
  fromPhone: fromPhone,
);

Map<String, Object?> _categoryToJson(Category c) => {
  'id': c.id,
  'name': c.name,
  'group': c.group.name,
  'budget': c.budgetCents,
  'icon': c.icon.name,
  'due': c.dueDay,
};

Category _category(Map<String, Object?> json) => Category(
  id: json['id'] as String,
  name: json['name'] as String,
  group: BudgetGroup.values.byName(json['group'] as String),
  budgetCents: json['budget'] as int,
  icon: CategoryIcon.fromName(json['icon'] as String),
  dueDay: json['due'] as int?,
);

Map<String, Object?> _map(Object? json) => (json as Map).cast();

List<Map<String, Object?>> _list(Object? json) => [
  for (final e in json as List? ?? const []) _map(e),
];

/// A calendar date, with no time or zone attached.
String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
