import 'due_item.dart';
import 'receipt_line.dart';
import 'repeating_entry.dart';
import 'waiting_entry.dart';
import 'wallet_payment.dart';

export 'due_item.dart';
export 'receipt_line.dart';
export 'repeating_entry.dart';

/// The Monday of [day]'s week, at midnight. Built from the date parts, since
/// subtracting a Duration can land on another day across a clock change.
DateTime mondayOf(DateTime day) =>
    DateTime(day.year, day.month, day.day - (day.weekday - 1));

/// The five groups of the monthly plan, in the owner's sheet order.
enum BudgetGroup { income, savings, bills, expenses, debt }

/// Which drawn icon a category shows. Presentation maps these to glyphs.
enum CategoryIcon {
  charging,
  food,
  care,
  shopping,
  misc,
  groceries,
  transport,
  home,
  health,
  fun,
  pay,
  savings,
  bill,
  loan;

  /// The rest are each group's default.
  static const everyday = [
    food,
    groceries,
    shopping,
    transport,
    charging,
    home,
    health,
    care,
    fun,
    misc,
  ];

  /// Stored by name; anything unknown falls back to [misc].
  static CategoryIcon fromName(String name) => CategoryIcon.values.firstWhere(
    (icon) => icon.name == name,
    orElse: () => misc,
  );
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.group,
    required this.budgetCents,
    required this.icon,
    this.dueDay,
  });

  final String id;
  final String name;
  final BudgetGroup group;

  final int budgetCents;
  final CategoryIcon icon;
  final int? dueDay;
}

class Transaction {
  const Transaction({
    required this.id,
    required this.categoryId,
    required this.amountCents,
    required this.date,
    this.note = '',
    this.location,
    this.createdAt,
    this.walletKey,
    Wallet? wallet,
    this.categoryGuessed = false,
    this.repeatingId,
    this.items = const [],
    this.splitBillId,
    // ignore: prefer_initializing_formals (named parameters can't be private)
  }) : _wallet = wallet;

  final String id;
  final String categoryId;

  /// When it was logged, as opposed to the day it happened.
  final DateTime? createdAt;

  /// Always positive; the category's group says whether it came in or went out.
  final int amountCents;
  final DateTime date;
  final String note;
  final String? location;

  /// The wallet notification this was added from ("google:…"), or null for
  /// an entry typed by hand.
  final String? walletKey;

  final Wallet? _wallet;

  /// Which wallet added it, read from [walletKey] unless given.
  Wallet? get wallet => _wallet ?? Wallet.fromKey(walletKey);

  /// The category was a fallback guess; saving or re-filing clears it.
  final bool categoryGuessed;

  /// The repeat this entry belongs to, or null.
  final String? repeatingId;

  /// The items of the split it was logged from, in bill order.
  final List<ReceiptLine> items;

  /// The saved group bill it was logged from, or null.
  final String? splitBillId;

  /// [location] and [repeatingId] take a function so they can be cleared to
  /// null.
  Transaction copyWith({
    String? categoryId,
    int? amountCents,
    DateTime? date,
    String? note,
    String? Function()? location,
    bool? categoryGuessed,
    String? Function()? repeatingId,
  }) => Transaction(
    id: id,
    categoryId: categoryId ?? this.categoryId,
    amountCents: amountCents ?? this.amountCents,
    date: date ?? this.date,
    note: note ?? this.note,
    location: location == null ? this.location : location(),
    createdAt: createdAt,
    walletKey: walletKey,
    wallet: wallet,
    categoryGuessed: categoryGuessed ?? this.categoryGuessed,
    repeatingId: repeatingId == null ? this.repeatingId : repeatingId(),
    items: items,
    splitBillId: splitBillId,
  );
}

class FinanceMonth {
  FinanceMonth({
    required DateTime month,
    required this.categories,
    required this.transactions,
    this.repeating = const [],
    List<Category> unplannedIncome = const [],
    this.fromPhone = false,
  }) : month = DateTime(month.year, month.month),
       incomeCandidates = unplannedIncome,
       unplannedIncome = [
         for (final c in unplannedIncome)
           if (transactions.any((t) => t.categoryId == c.id)) c,
       ];

  final DateTime month;
  final List<Category> categories;
  final List<Transaction> transactions;

  /// The user's active repeats, whether or not this month has logged them.
  final List<RepeatingEntry> repeating;

  /// Income categories this month's plan lacks but has pay logged under, so
  /// it keeps its name and stays income. Those with no entry are dropped.
  final List<Category> unplannedIncome;

  /// [unplannedIncome] before the ones with no entry were dropped, so a
  /// waiting entry can still bring its category back.
  final List<Category> incomeCandidates;

  /// The server couldn't be reached: this is what was last loaded.
  final bool fromPhone;

  /// What an entry can be filed under: the plan, then [unplannedIncome].
  late final List<Category> loggedCategories = [
    ...categories,
    ...unplannedIncome,
  ];

  late final Map<String, Category> _byId = {
    for (final c in categories) c.id: c,
  };

  late final Map<String, int> _spent = () {
    final totals = <String, int>{};
    for (final t in transactions) {
      totals.update(
        t.categoryId,
        (v) => v + t.amountCents,
        ifAbsent: () => t.amountCents,
      );
    }
    return totals;
  }();

  late final Map<String, Category> _loggedById = {
    for (final c in loggedCategories) c.id: c,
  };

  /// Only what's in the plan; null means [id] can't take a new entry.
  Category? category(String id) => _byId[id];

  /// The category to show for something already logged.
  Category? loggedCategory(String id) => _loggedById[id];

  int spentCents(String categoryId) => _spent[categoryId] ?? 0;

  List<Category> inGroup(BudgetGroup group) =>
      categories.where((c) => c.group == group).toList();

  List<Category> get expenses => inGroup(BudgetGroup.expenses);

  int plannedCents(BudgetGroup group) =>
      inGroup(group).fold(0, (s, c) => s + c.budgetCents);

  int loggedCents(BudgetGroup group) => loggedCategories
      .where((c) => c.group == group)
      .fold(0, (s, c) => s + spentCents(c.id));

  bool hasGroup(BudgetGroup group) =>
      loggedCategories.any((c) => c.group == group);

  /// [group]'s categories that haven't reached their plan yet: bills still
  /// due, savings still to make.
  List<Category> unpaid(BudgetGroup group) =>
      inGroup(group).where((c) => spentCents(c.id) < c.budgetCents).toList();

  /// No expense categories means there's no budget to spend against yet.
  bool get hasBudget => expenses.isNotEmpty;

  int get expenseBudgetCents => expenses.fold(0, (s, c) => s + c.budgetCents);

  /// Negative once spending passes the expense budget.
  int get leftToSpendCents =>
      expenses.fold(0, (s, c) => s + c.budgetCents - spentCents(c.id));

  int overCents(Category c) => spentCents(c.id) - c.budgetCents;

  int usedPercent(Category c) => c.budgetCents == 0
      ? (spentCents(c.id) > 0 ? 100 : 0)
      : spentCents(c.id) * 100 ~/ c.budgetCents;

  List<Category> get expensesByTrouble {
    double share(Category c) {
      final spent = spentCents(c.id);
      if (c.budgetCents > 0) return spent / c.budgetCents;
      // With no budget, any spending outranks every share and none ranks last.
      return spent > 0 ? double.infinity : -1;
    }

    // Indexed so ties keep plan order: List.sort isn't stable.
    final indexed = expenses.indexed.toList()
      ..sort((a, b) {
        final overA = overCents(a.$2);
        final overB = overCents(b.$2);
        if ((overA > 0) != (overB > 0)) return overA > 0 ? -1 : 1;
        final byShare = share(b.$2).compareTo(share(a.$2));
        final int result;
        if (overA > 0) {
          result = overA != overB ? overB - overA : byShare;
        } else {
          result = byShare != 0 ? byShare : overB - overA;
        }
        return result != 0 ? result : a.$1 - b.$1;
      });
    return [for (final (_, c) in indexed) c];
  }

  List<Category> get overBudget =>
      expensesByTrouble.where((c) => overCents(c) > 0).toList();

  List<Category> get expensesOverFirst => [
    ...overBudget,
    ...expenses.where((c) => overCents(c) <= 0),
  ];

  bool isIncome(Transaction t) =>
      _loggedById[t.categoryId]?.group == BudgetGroup.income;

  /// Everything that left: savings, bills, expenses and debt.
  int get outCents => transactions
      .where((t) => !isIncome(t))
      .fold(0, (s, t) => s + t.amountCents);

  /// Newest first; same-day entries keep their logged order, latest first.
  List<Transaction> get newestFirst {
    final indexed = transactions.indexed.toList()
      ..sort((a, b) {
        final byDate = b.$2.date.compareTo(a.$2.date);
        return byDate != 0 ? byDate : b.$1.compareTo(a.$1);
      });
    return [for (final (_, t) in indexed) t];
  }

  Transaction? get lastLogged {
    Transaction? last;
    for (final t in transactions) {
      final at = t.createdAt;
      if (at == null) continue;
      if (last == null || at.isAfter(last.createdAt!)) last = t;
    }
    return last ?? newestFirst.firstOrNull;
  }

  /// Starts on the 1st when the week began last month, so Home's figure never
  /// includes spending its list doesn't show.
  int outThisWeekCents(DateTime today) {
    final monday = mondayOf(today);
    return transactions
        .where((t) => !isIncome(t) && !t.date.isBefore(monday))
        .fold(0, (s, t) => s + t.amountCents);
  }

  /// What's gone to expenses by the end of each day of the month, from the
  /// 1st through [today] (or the whole month once it's past).
  List<int> expensesByDay(DateTime today) {
    final last = today.year == month.year && today.month == month.month
        ? today.day
        : length;
    final perDay = List.filled(last, 0);
    for (final t in transactions) {
      if (_byId[t.categoryId]?.group != BudgetGroup.expenses) continue;
      if (t.date.day <= last) perDay[t.date.day - 1] += t.amountCents;
    }
    var total = 0;
    return [for (final d in perDay) total += d];
  }

  /// This month as if [ids] had never been logged; the same month when
  /// there's nothing to leave out.
  FinanceMonth without(Set<String> ids) {
    if (!transactions.any((t) => ids.contains(t.id))) return this;
    return FinanceMonth(
      month: month,
      categories: categories,
      transactions: [
        for (final t in transactions)
          if (!ids.contains(t.id)) t,
      ],
      repeating: repeating,
      unplannedIncome: incomeCandidates,
      fromPhone: fromPhone,
    );
  }

  /// This month with the entries still on the phone laid over it: one with
  /// the same id is replaced, one dated here is added, and a deleted one is
  /// dropped. The same month when none of them touches it.
  FinanceMonth withWaiting(List<WaitingEntry> waiting) {
    bool here(WaitingEntry w) =>
        !w.deleted &&
        w.transaction.date.year == month.year &&
        w.transaction.date.month == month.month;
    final byId = {for (final w in waiting) w.transaction.id: w};
    final have = {for (final t in transactions) t.id};
    if (!byId.values.any((w) => have.contains(w.transaction.id) || here(w))) {
      return this;
    }
    return FinanceMonth(
      month: month,
      categories: categories,
      transactions: [
        for (final t in transactions)
          if (byId[t.id] case final w?) ...[
            // The repeat link is the server's: the phone copy has none.
            if (here(w))
              w.transaction.copyWith(repeatingId: () => t.repeatingId),
          ] else
            t,
        for (final w in byId.values)
          if (here(w) && !have.contains(w.transaction.id)) w.transaction,
      ],
      repeating: repeating,
      unplannedIncome: incomeCandidates,
      fromPhone: fromPhone,
    );
  }

  String repeatTitle(RepeatingEntry repeat) {
    final place = repeat.location?.trim() ?? '';
    if (place.isNotEmpty) return place;
    final note = repeat.note.trim();
    if (note.isNotEmpty) return note;
    return _loggedById[repeat.categoryId]?.name ?? 'No category';
  }

  /// The repeats still to log for this month, by due day then title. The
  /// current month shows each from 7 days before its day; a past month shows
  /// all it missed, and a future month none.
  List<RepeatingEntry> dueRepeats(DateTime today) {
    final thisMonth = DateTime(today.year, today.month);
    if (month.isAfter(thisMonth)) return const [];
    final current = month == thisMonth;
    final logged = {for (final t in transactions) ?t.repeatingId};
    return [
      for (final r in repeating)
        if (month.isAfter(r.startsMonth) &&
            _byId.containsKey(r.categoryId) &&
            !logged.contains(r.id) &&
            (!current || today.day >= r.dueDay(month) - 7))
          r,
    ]..sort((a, b) {
      final byDay = a.dueDay(month) - b.dueDay(month);
      if (byDay != 0) return byDay;
      return repeatTitle(a)
          .toLowerCase()
          .compareTo(repeatTitle(b).toLowerCase());
    });
  }

  /// [dueRepeats] and the Budget bills still to log, by due day then title.
  List<DueItem> dueItems(DateTime today) =>
      [
        for (final r in dueRepeats(today))
          DueItem(
            id: r.id,
            categoryId: r.categoryId,
            amountCents: r.amountCents,
            day: r.dueDay(month),
            title: repeatTitle(r),
            repeat: r,
          ),
        ..._dueBills(today),
      ]..sort((a, b) {
        final byDay = a.day - b.day;
        if (byDay != 0) return byDay;
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });

  Iterable<DueItem> _dueBills(DateTime today) sync* {
    if (month != DateTime(today.year, today.month)) return;
    // A category with its own repeats is left to them.
    final taken = {
      for (final t in transactions) t.categoryId,
      for (final r in repeating) r.categoryId,
    };
    for (final c in categories) {
      final dueDay = c.dueDay;
      if (dueDay == null || c.budgetCents <= 0 || taken.contains(c.id)) {
        continue;
      }
      if (c.group != BudgetGroup.bills && c.group != BudgetGroup.debt) {
        continue;
      }
      final day = dayInMonth(dueDay, month);
      if (today.day < day - 7) continue;
      yield DueItem(
        id: 'bill:${c.id}',
        categoryId: c.id,
        amountCents: c.budgetCents,
        day: day,
        title: c.name,
      );
    }
  }

  int get length => DateTime(month.year, month.month + 1, 0).day;

  /// Days after [today] until the month ends; 0 once it's over.
  int daysLeft(DateTime today) {
    final last = length;
    final day = DateTime(today.year, today.month, today.day);
    if (day.isBefore(month)) return last;
    if (day.year != month.year || day.month != month.month) return 0;
    return last - day.day;
  }
}
