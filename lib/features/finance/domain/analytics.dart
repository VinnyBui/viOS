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

const historyMonths = 6;

DateTime historyStart(DateTime today) =>
    DateTime(today.year, today.month - (historyMonths - 1));

/// A run of days, both ends included.
class Span {
  const Span(this.first, this.last);

  Span.month(DateTime month)
    : first = DateTime(month.year, month.month),
      last = DateTime(month.year, month.month + 1, 0);

  final DateTime first, last;

  bool contains(DateTime date) =>
      !date.isBefore(first) &&
      date.isBefore(DateTime(last.year, last.month, last.day + 1));
}

/// The days of each weekly bar.
const weekDays = [(1, 7), (8, 14), (15, 21), (22, 28), (29, 31)];

/// [month]'s days in the given week; null when it is too short to have any.
Span? weekOf(DateTime month, int week) {
  final (from, to) = weekDays[week];
  final length = DateTime(month.year, month.month + 1, 0).day;
  if (from > length) return null;
  return Span(
    DateTime(month.year, month.month, from),
    DateTime(month.year, month.month, to < length ? to : length),
  );
}

/// What one month is set against: the month before it.
class Comparison {
  const Comparison({
    required this.before,
    required this.beforeCents,
    this.differenceCents,
    this.sameDays = false,
  });

  final DateTime before;

  /// What [before] had spent: by the same day when [sameDays], else in all.
  final int beforeCents;

  /// Positive when more has been spent this time. Null on the 1st, when there
  /// is too little to compare and only [before]'s total is worth saying.
  final int? differenceCents;

  /// The month isn't over, so only the days so far of [before] count.
  final bool sameDays;
}

class MonthSpend {
  const MonthSpend({
    required this.month,
    required this.cents,
    required this.soFar,
  });

  final DateTime month;
  final int cents;

  final bool soFar;
}

/// The average over the finished months of a period.
class MonthAverage {
  const MonthAverage({
    required this.cents,
    required this.months,
    required this.latest,
  });

  final int cents;

  /// How many finished months went into it.
  final int months;

  final DateTime latest;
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

  final String name;
  final int cents;
  final int visits;
}

class TopPlaces {
  const TopPlaces({required this.places, required this.anyPlaced});

  final List<PlaceSpend> places;

  /// True even when no place has been visited twice.
  final bool anyPlaced;
}

sealed class DrillIn {
  const DrillIn(this.span);

  /// The period it was opened from, so the entries match the row.
  final Span span;
}

final class DrillCategory extends DrillIn {
  const DrillCategory(this.categoryId, super.span);
  final String categoryId;
}

final class DrillPlace extends DrillIn {
  const DrillPlace(this.key, super.span);
  final String key;
}

final class DrillDays extends DrillIn {
  const DrillDays(super.span);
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

/// Every entry from [start] to today, with what's needed to add them up.
class SpendingHistory {
  SpendingHistory({
    required DateTime today,
    required List<Transaction> entries,
    required List<Category> categories,
    DateTime? start,
    this.hasEarlier = false,
  }) : today = DateTime(today.year, today.month, today.day),
       start = start ?? historyStart(today),
       categories = {for (final c in categories) c.id: c},
       entries = [
         for (final t in entries)
           if (!t.date.isBefore(start ?? historyStart(today)) &&
               t.date.isBefore(
                 DateTime(today.year, today.month, today.day + 1),
               ))
             t,
       ];

  final DateTime today;

  /// The first day that was read.
  final DateTime start;

  /// Oldest first, nothing dated after [today].
  final List<Transaction> entries;

  final Map<String, Category> categories;

  /// Something was logged before [start].
  final bool hasEarlier;

  DateTime get thisMonth => DateTime(today.year, today.month);

  bool get isEmpty => entries.isEmpty && !hasEarlier;

  bool _isSpending(Transaction t) =>
      spendingGroups.contains(categories[t.categoryId]?.group);

  Iterable<Transaction> get _spending => entries.where(_isSpending);

  Iterable<Transaction> _spendingIn(Span span) =>
      _spending.where((t) => span.contains(t.date));

  static int _sum(Iterable<Transaction> list) =>
      list.fold(0, (s, t) => s + t.amountCents);

  int total(Span span) => _sum(_spendingIn(span));

  int categoryTotal(String categoryId, Span span) =>
      _sum(_spendingIn(span).where((t) => t.categoryId == categoryId));

  /// The month of the first entry, no earlier than [start]; null with nothing
  /// logged.
  DateTime? get _firstMonth {
    if (hasEarlier) return start;
    if (entries.isEmpty) return null;
    final first = entries
        .map((t) => t.date)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    return DateTime(first.year, first.month);
  }

  bool _loggedBy(DateTime month) {
    final first = _firstMonth;
    return first != null && !first.isAfter(month);
  }

  /// Null when nothing was logged before [month].
  Comparison? comparison(DateTime month) {
    final before = DateTime(month.year, month.month - 1);
    if (!_loggedBy(before)) return null;
    final whole = Span.month(before);
    final cents = total(Span.month(month));
    if (month != thisMonth) {
      return Comparison(
        before: before,
        beforeCents: total(whole),
        differenceCents: cents - total(whole),
      );
    }
    if (today.day == 1) {
      return Comparison(before: before, beforeCents: total(whole));
    }
    final day = today.day < whole.last.day ? today.day : whole.last.day;
    final soFar = total(Span(before, DateTime(before.year, before.month, day)));
    return Comparison(
      before: before,
      beforeCents: soFar,
      differenceCents: cents - soFar,
      sameDays: true,
    );
  }

  /// The last [count] months, oldest first, ending with this one. Months before
  /// the first entry are left out.
  List<MonthSpend> monthly(int count) => [
    for (var i = count - 1; i >= 0; i--)
      if (DateTime(today.year, today.month - i) case final month
          when _loggedBy(month))
        MonthSpend(
          month: month,
          cents: total(Span.month(month)),
          soFar: i == 0,
        ),
  ];

  /// Null with no finished month among the last [count].
  MonthAverage? average(int count) {
    final done = [
      for (final m in monthly(count))
        if (!m.soFar) m,
    ];
    if (done.isEmpty) return null;
    return MonthAverage(
      cents: (done.fold(0, (s, m) => s + m.cents) / done.length).round(),
      months: done.length,
      latest: done.last.month,
    );
  }

  /// What had been spent by the end of each day of [month], up to today.
  /// Empty when nothing was logged by then.
  List<int> running(DateTime month) {
    if (!_loggedBy(month)) return const [];
    final days = month == thisMonth ? today.day : Span.month(month).last.day;
    final perDay = List.filled(days, 0);
    for (final t in _spendingIn(Span.month(month))) {
      if (t.date.day <= days) perDay[t.date.day - 1] += t.amountCents;
    }
    var sum = 0;
    return [for (final cents in perDay) sum += cents];
  }

  /// One total per [weekDays].
  List<int> weekly(DateTime month) => [
    for (var i = 0; i < weekDays.length; i++)
      switch (weekOf(month, i)) {
        final week? => total(week),
        null => 0,
      },
  ];

  /// Every category spent on in [span], the most first.
  List<CategorySpend> categorySpend(Span span) {
    final totals = <String, int>{};
    for (final t in _spendingIn(span)) {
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

  /// Places visited at least twice in [span], most visits first.
  TopPlaces places(Span span) {
    final names = <String, String>{};
    final cents = <String, int>{};
    final visits = <String, int>{};
    // Oldest first, so the last spelling seen is the newest.
    for (final t in _oldestFirst(_spendingIn(span))) {
      final place = t.location?.trim() ?? '';
      if (place.isEmpty) continue;
      final key = placeKey(place);
      names[key] = place;
      cents[key] = (cents[key] ?? 0) + t.amountCents;
      visits[key] = (visits[key] ?? 0) + 1;
    }
    final places =
        [
          for (final MapEntry(:key, :value) in visits.entries)
            if (value >= 2)
              PlaceSpend(
                key: key,
                name: names[key]!,
                cents: cents[key]!,
                visits: value,
              ),
        ]..sort((a, b) {
          var order = b.visits - a.visits;
          if (order == 0) order = b.cents - a.cents;
          return order != 0 ? order : a.key.compareTo(b.key);
        });
    return TopPlaces(places: places, anyPlaced: visits.isNotEmpty);
  }

  List<Transaction> drillIn(DrillIn filter) {
    final inSpan = _spendingIn(filter.span);
    final found = switch (filter) {
      DrillCategory(:final categoryId) => inSpan.where(
        (t) => t.categoryId == categoryId,
      ),
      DrillPlace(:final key) => inSpan.where((t) {
        final place = t.location?.trim() ?? '';
        return place.isNotEmpty && placeKey(place) == key;
      }),
      DrillDays() => inSpan,
    };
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
