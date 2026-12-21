/// What the Analytics page shows, worked out from the logged entries.
///
/// "Spending" is expenses, bills and debt. Savings and income are never in it.
library;

import 'finance_month.dart';

const spendingGroups = [
  BudgetGroup.expenses,
  BudgetGroup.bills,
  BudgetGroup.debt,
];

/// How many months the history covers, the current one included.
const historyMonths = 6;

/// The first month of the history that ends with [today]'s.
DateTime historyStart(DateTime today) =>
    DateTime(today.year, today.month - (historyMonths - 1));

/// A spending total and its three parts.
class Spending {
  const Spending({
    this.expensesCents = 0,
    this.billsCents = 0,
    this.debtCents = 0,
  });

  final int expensesCents, billsCents, debtCents;

  int get totalCents => expensesCents + billsCents + debtCents;
}

/// This month so far against the same days of last month.
class Comparison {
  const Comparison({
    required this.from,
    required this.to,
    required this.cents,
    required this.lastFrom,
    required this.lastTo,
    required this.lastCents,
    required this.lastFullCents,
  });

  /// This month's range, both days included.
  final DateTime from, to;
  final int cents;

  /// Last month's matching range, clamped to that month's length.
  final DateTime lastFrom, lastTo;
  final int lastCents;

  /// All of last month.
  final int lastFullCents;

  /// Positive when more has been spent this time.
  int get differenceCents => cents - lastCents;
}

class MonthSpend {
  const MonthSpend({
    required this.month,
    required this.cents,
    required this.soFar,
  });

  final DateTime month;
  final int cents;

  /// The current month, which isn't over.
  final bool soFar;
}

class CategorySpend {
  const CategorySpend({required this.category, required this.cents});

  /// Its budgetCents is 0; ask the month with [budgetCents].
  final Category category;
  final int cents;

  /// The month's budget for it; null when it isn't an expense category or
  /// has none, so only the amount shows.
  int? budgetCents(FinanceMonth month) {
    final planned = month.category(category.id);
    if (planned == null ||
        planned.group != BudgetGroup.expenses ||
        planned.budgetCents <= 0) {
      return null;
    }
    return planned.budgetCents;
  }

  /// What's left of the budget, negative once over; null without one.
  int? leftCents(FinanceMonth month) => switch (budgetCents(month)) {
    final budget? => budget - cents,
    null => null,
  };
}

class CategoryBreakdown {
  const CategoryBreakdown({required this.top, required this.otherCents});

  /// Largest first.
  final List<CategorySpend> top;

  /// Everything past [top].
  final int otherCents;
}

class PlaceSpend {
  const PlaceSpend({
    required this.key,
    required this.name,
    required this.cents,
    required this.visits,
  });

  /// What [placeKey] gives for every spelling of it.
  final String key;

  /// The newest spelling.
  final String name;
  final int cents;
  final int visits;
}

class TopPlaces {
  const TopPlaces({required this.places, required this.unplacedCount});

  final List<PlaceSpend> places;

  /// Spending entries left out for having no place.
  final int unplacedCount;
}

/// Which number to list the entries behind.
sealed class DrillIn {
  const DrillIn();
}

/// A category in Biggest categories, this month.
final class DrillCategory extends DrillIn {
  const DrillCategory(this.categoryId);
  final String categoryId;
}

/// "Other": this month's categories past the top ones.
final class DrillOther extends DrillIn {
  const DrillOther();
}

/// A top place, over the whole history.
final class DrillPlace extends DrillIn {
  const DrillPlace(this.key);
  final String key;
}

/// A bar of the monthly chart.
final class DrillMonth extends DrillIn {
  const DrillMonth(this.month);
  final DateTime month;
}

final _trailingNumber = RegExp(r'(\s+#?|#)\s*\d+$');
final _trailingMarks = RegExp(r'[^\p{L}\p{M}\p{N}]+$', unicode: true);
final _punctuation = RegExp(r'[^\p{L}\p{M}\p{N}\s]', unicode: true);
final _spaces = RegExp(r'\s+');

/// What two spellings of a place share: case, punctuation and a trailing
/// store number don't count. Misspellings stay apart.
String placeKey(String place) {
  final lower = place.trim().toLowerCase();
  final key = lower
      .replaceFirst(_trailingMarks, '')
      .replaceFirst(_trailingNumber, '')
      .replaceAll(_punctuation, '')
      .replaceAll(_spaces, ' ')
      .trim();
  // A place that is nothing but marks or digits stays itself.
  return key.isEmpty ? lower : key;
}

/// Every entry of this month and the five before, with what's needed to add
/// them up.
class SpendingHistory {
  SpendingHistory({
    required DateTime today,
    required List<Transaction> entries,
    required List<Category> categories,
    this.hasEarlier = false,
  }) : today = DateTime(today.year, today.month, today.day),
       categories = {for (final c in categories) c.id: c},
       entries = [
         for (final t in entries)
           if (!t.date.isBefore(historyStart(today)) &&
               t.date.isBefore(
                 DateTime(today.year, today.month, today.day + 1),
               ))
             t,
       ];

  final DateTime today;

  /// Oldest first, nothing dated after [today].
  final List<Transaction> entries;

  /// By id, including ones since removed from the budget.
  final Map<String, Category> categories;

  /// Something was logged before the six months.
  final bool hasEarlier;

  DateTime get thisMonth => DateTime(today.year, today.month);

  /// Nothing to chart at all.
  bool get isEmpty => entries.isEmpty && !hasEarlier;

  bool _isSpending(Transaction t) =>
      spendingGroups.contains(categories[t.categoryId]?.group);

  static bool _inMonth(Transaction t, DateTime month) =>
      t.date.year == month.year && t.date.month == month.month;

  Iterable<Transaction> get _spending => entries.where(_isSpending);

  Iterable<Transaction> _spendingIn(DateTime month) =>
      _spending.where((t) => _inMonth(t, month));

  static int _sum(Iterable<Transaction> list) =>
      list.fold(0, (s, t) => s + t.amountCents);

  /// This month so far.
  Spending get spending {
    int of(BudgetGroup group) => _sum(
      _spendingIn(thisMonth)
          .where((t) => categories[t.categoryId]!.group == group),
    );
    return Spending(
      expensesCents: of(BudgetGroup.expenses),
      billsCents: of(BudgetGroup.bills),
      debtCents: of(BudgetGroup.debt),
    );
  }

  /// Put into savings this month; never part of [spending].
  int get savedCents => _sum(
    entries.where(
      (t) =>
          _inMonth(t, thisMonth) &&
          categories[t.categoryId]?.group == BudgetGroup.savings,
    ),
  );

  /// The month of the first entry, no earlier than the history's start; null
  /// with nothing logged.
  DateTime? get _firstMonth {
    if (hasEarlier) return historyStart(today);
    if (entries.isEmpty) return null;
    final first = entries
        .map((t) => t.date)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    return DateTime(first.year, first.month);
  }

  /// Null when nothing was logged before this month.
  Comparison? get comparison {
    final first = _firstMonth;
    if (first == null || !first.isBefore(thisMonth)) return null;
    final last = DateTime(today.year, today.month - 1);
    final length = DateTime(today.year, today.month, 0).day;
    final lastTo = DateTime(
      last.year,
      last.month,
      today.day < length ? today.day : length,
    );
    final lastMonth = _spendingIn(last).toList();
    return Comparison(
      from: thisMonth,
      to: today,
      cents: _sum(_spendingIn(thisMonth)),
      lastFrom: last,
      lastTo: lastTo,
      lastCents: _sum(lastMonth.where((t) => t.date.day <= lastTo.day)),
      lastFullCents: _sum(lastMonth),
    );
  }

  /// Oldest first; months before the first entry are left out.
  List<MonthSpend> get monthly {
    final first = _firstMonth;
    if (first == null) return const [];
    return [
      for (var i = historyMonths - 1; i >= 0; i--)
        if (DateTime(today.year, today.month - i) case final month
            when !month.isBefore(first))
          MonthSpend(
            month: month,
            cents: _sum(_spendingIn(month)),
            soFar: i == 0,
          ),
    ];
  }

  /// This month's categories by spending, largest first.
  List<CategorySpend> get _ranked {
    final totals = <String, int>{};
    for (final t in _spendingIn(thisMonth)) {
      totals.update(
        t.categoryId,
        (v) => v + t.amountCents,
        ifAbsent: () => t.amountCents,
      );
    }
    return [
      for (final MapEntry(:key, :value) in totals.entries)
        CategorySpend(category: categories[key]!, cents: value),
    ]..sort((a, b) {
      final bySpend = b.cents - a.cents;
      return bySpend != 0
          ? bySpend
          : a.category.name.toLowerCase().compareTo(
              b.category.name.toLowerCase(),
            );
    });
  }

  CategoryBreakdown biggestCategories([int count = 5]) {
    final ranked = _ranked;
    return CategoryBreakdown(
      top: ranked.take(count).toList(),
      otherCents: ranked.skip(count).fold(0, (s, c) => s + c.cents),
    );
  }

  /// Over the six months, by amount.
  TopPlaces topPlaces([int count = 5]) {
    final names = <String, String>{};
    final cents = <String, int>{};
    final visits = <String, int>{};
    var unplaced = 0;
    // Oldest first, so the last spelling seen is the newest.
    for (final t in _oldestFirst(_spending)) {
      final place = t.location?.trim() ?? '';
      if (place.isEmpty) {
        unplaced++;
        continue;
      }
      final key = placeKey(place);
      names[key] = place;
      cents[key] = (cents[key] ?? 0) + t.amountCents;
      visits[key] = (visits[key] ?? 0) + 1;
    }
    final places =
        [
          for (final MapEntry(:key, :value) in cents.entries)
            PlaceSpend(
              key: key,
              name: names[key]!,
              cents: value,
              visits: visits[key]!,
            ),
        ]..sort((a, b) {
          final bySpend = b.cents - a.cents;
          return bySpend != 0 ? bySpend : a.key.compareTo(b.key);
        });
    return TopPlaces(
      places: places.take(count).toList(),
      unplacedCount: unplaced,
    );
  }

  /// The entries behind a number, newest first.
  List<Transaction> drillIn(DrillIn filter) {
    final Iterable<Transaction> found;
    switch (filter) {
      case DrillCategory(:final categoryId):
        found = _spendingIn(thisMonth).where((t) => t.categoryId == categoryId);
      case DrillOther():
        final top = {for (final c in biggestCategories().top) c.category.id};
        found = _spendingIn(thisMonth)
            .where((t) => !top.contains(t.categoryId));
      case DrillPlace(:final key):
        found = _spending.where((t) {
          final place = t.location?.trim() ?? '';
          return place.isNotEmpty && placeKey(place) == key;
        });
      case DrillMonth(:final month):
        found = _spendingIn(month);
    }
    return _oldestFirst(found).reversed.toList();
  }

  /// By day, then when logged, then the order given.
  static List<Transaction> _oldestFirst(Iterable<Transaction> list) {
    final indexed = list.indexed.toList()
      ..sort((a, b) {
        var order = a.$2.date.compareTo(b.$2.date);
        final at = a.$2.createdAt, bt = b.$2.createdAt;
        if (order == 0 && at != null && bt != null) order = at.compareTo(bt);
        return order != 0 ? order : a.$1.compareTo(b.$1);
      });
    return [for (final (_, t) in indexed) t];
  }
}
