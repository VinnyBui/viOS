import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/money.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import '../../../dev/finance_fixtures.dart';

void main() {
  group('formatMoney', () {
    test('groups thousands and keeps two decimals', () {
      expect(formatMoney(180272), r'$1,802.72');
      expect(formatMoney(5), r'$0.05');
      expect(formatMoney(0), r'$0.00');
      expect(formatMoney(98765432100), r'$987,654,321.00');
    });

    test('uses a true minus and an optional plus', () {
      expect(formatMoney(-1840), r'−$18.40');
      expect(formatMoney(100000, signed: true), r'+$1,000.00');
      expect(formatMoney(0, signed: true), r'$0.00');
    });
  });

  test('this week starts on the 1st when it began last month', () {
    // Oct 1, 2026 is a Thursday.
    final month = FinanceMonth(
      month: DateTime(2026, 10),
      categories: const [],
      transactions: [
        Transaction(
          id: 'a',
          categoryId: 'eat',
          amountCents: 500,
          date: DateTime(2026, 10, 1),
        ),
      ],
    );
    expect(month.outThisWeekCents(DateTime(2026, 10, 2)), 500);
    expect(month.outThisWeekCents(DateTime(2026, 10, 5)), 0);
  });

  test('mondayOf finds the Monday across months and years', () {
    expect(mondayOf(DateTime(2027, 1, 1, 9)), DateTime(2026, 12, 28));
    expect(mondayOf(DateTime(2027, 1, 4)), DateTime(2027, 1, 4));
    expect(mondayOf(DateTime(2027, 1, 10, 23, 59)), DateTime(2027, 1, 4));
  });

  group('demo month (the owner sheet, Oct 24)', () {
    test('matches the sheet totals', () {
      expect(demoMonth.expenseBudgetCents, 77000);
      expect(demoMonth.leftToSpendCents, 19254);
      expect(demoMonth.outCents, 180272);
      expect(demoMonth.outThisWeekCents(fixtureToday), 17287);
      expect(demoMonth.overBudget.map((c) => c.name), ['Eat Out']);
    });

    test('newest first keeps the latest same-day entry on top', () {
      final ids = demoMonth.newestFirst.take(3).map((t) => t.id);
      expect(ids, ['t16', 't15', 't14']);
    });

    test('last logged goes by when it was added, not the day it is dated', () {
      final month = FinanceMonth(
        month: DateTime(2026, 11),
        categories: const [],
        transactions: [
          Transaction(
            id: 'ahead',
            categoryId: 'streaming',
            amountCents: 1399,
            date: DateTime(2026, 11, 28),
            createdAt: DateTime(2026, 11, 1, 9),
          ),
          Transaction(
            id: 'today',
            categoryId: 'groceries',
            amountCents: 4210,
            date: DateTime(2026, 11, 5),
            createdAt: DateTime(2026, 11, 5, 18),
          ),
        ],
      );
      expect(month.lastLogged?.id, 'today');
    });

    test('last logged falls back to the newest date without log times', () {
      expect(demoMonth.lastLogged?.id, 't16');
    });

    test('expenses by day run from the 1st to today and add up', () {
      final days = demoMonth.expensesByDay(fixtureToday);
      expect(days, hasLength(fixtureToday.day));
      expect(days.last, 77000 - 19254);
      for (var i = 1; i < days.length; i++) {
        expect(days[i], greaterThanOrEqualTo(days[i - 1]));
      }
      expect(demoMonth.expensesByDay(DateTime(2026, 11, 2)), hasLength(31));
    });

    test('days left counts to the end of the month', () {
      expect(demoMonth.daysLeft(fixtureToday), 7);
      expect(demoMonth.daysLeft(DateTime(2026, 10, 31)), 0);
      expect(demoMonth.daysLeft(DateTime(2026, 11, 2)), 0);
      expect(demoMonth.daysLeft(DateTime(2026, 9, 30)), 31);
    });
  });

  group('dueRepeats', () {
    RepeatingEntry repeat(
      String id, {
      int day = 16,
      DateTime? starts,
      String category = 'bills',
      String note = '',
      String? location,
    }) => RepeatingEntry(
      id: id,
      categoryId: category,
      amountCents: 4500,
      note: note,
      location: location,
      dayOfMonth: day,
      startsMonth: starts ?? DateTime(2026, 1),
    );

    FinanceMonth monthOf(
      DateTime month,
      List<RepeatingEntry> repeating, {
      List<Transaction> transactions = const [],
    }) => FinanceMonth(
      month: month,
      categories: const [
        Category(
          id: 'bills',
          name: 'Bills',
          group: BudgetGroup.bills,
          budgetCents: 10000,
          icon: CategoryIcon.bill,
        ),
      ],
      transactions: transactions,
      repeating: repeating,
    );

    List<String> due(FinanceMonth month, DateTime today) => [
      for (final r in month.dueRepeats(today)) r.id,
    ];

    final october = DateTime(2026, 10);

    test('shows from 7 days before the due day until the month ends', () {
      final month = monthOf(october, [repeat('a', day: 16)]);
      expect(due(month, DateTime(2026, 10, 8)), isEmpty);
      expect(due(month, DateTime(2026, 10, 9)), ['a']);
      expect(due(month, DateTime(2026, 10, 31)), ['a']);
    });

    test('a day in the first 8 shows from the 1st', () {
      final month = monthOf(october, [repeat('a', day: 8)]);
      expect(due(month, DateTime(2026, 10, 1)), ['a']);
    });

    test('day 31 falls on the last day of a short month', () {
      final r = repeat('a', day: 31);
      expect(r.dueDay(DateTime(2026, 11)), 30);
      expect(r.dueDay(DateTime(2027, 2)), 28);
      expect(r.dueDay(DateTime(2028, 2)), 29);
      expect(r.dueDay(DateTime(2026, 12)), 31);
      final november = monthOf(DateTime(2026, 11), [r]);
      expect(due(november, DateTime(2026, 11, 22)), isEmpty);
      expect(due(november, DateTime(2026, 11, 23)), ['a']);
    });

    test('nothing up to and including the month it started', () {
      final month = monthOf(october, [
        repeat('same', starts: october),
        repeat('later', starts: DateTime(2026, 11)),
        repeat('before', starts: DateTime(2026, 9)),
      ]);
      expect(due(month, DateTime(2026, 10, 20)), ['before']);
    });

    test('a past month shows what it missed, whatever the day', () {
      final month = monthOf(DateTime(2026, 9), [repeat('a', day: 28)]);
      expect(due(month, DateTime(2026, 10, 1)), ['a']);
    });

    test('a future month shows nothing', () {
      final month = monthOf(DateTime(2026, 11), [repeat('a', day: 1)]);
      expect(due(month, DateTime(2026, 10, 31)), isEmpty);
    });

    test('hides while its category is not in the plan', () {
      final month = monthOf(october, [repeat('a', category: 'gone')]);
      expect(due(month, DateTime(2026, 10, 20)), isEmpty);
    });

    test('is not due once logged, and is again if that is left out', () {
      final month = monthOf(
        october,
        [repeat('a')],
        transactions: [
          Transaction(
            id: 't',
            categoryId: 'bills',
            amountCents: 4500,
            date: DateTime(2026, 10, 2),
            repeatingId: 'a',
          ),
        ],
      );
      final today = DateTime(2026, 10, 20);
      expect(due(month, today), isEmpty);
      expect(due(month.without({'t'}), today), ['a']);
    });

    test('titles by place, note, category, and sorts by day then title', () {
      final repeats = [
        repeat('place', day: 3, location: 'Verizon', note: 'Phone'),
        repeat('note', day: 3, note: 'gym'),
        repeat('category', day: 3),
        repeat('first', day: 1, note: 'Zzz'),
        repeat('none', day: 20, category: 'gone'),
      ];
      final month = monthOf(october, repeats);
      expect(
        [for (final r in repeats) month.repeatTitle(r)],
        ['Verizon', 'gym', 'Bills', 'Zzz', 'No category'],
      );
      expect(due(month, DateTime(2026, 10, 20)), [
        'first',
        'category',
        'note',
        'place',
      ]);
    });

    test('copyWith keeps the link unless told to clear it', () {
      final entry = Transaction(
        id: 't',
        categoryId: 'bills',
        amountCents: 1,
        date: october,
        repeatingId: 'a',
      );
      expect(entry.copyWith(amountCents: 2).repeatingId, 'a');
      expect(entry.copyWith(repeatingId: () => null).repeatingId, isNull);
    });
  });

  group('dueItems bills', () {
    Category bill(
      String id, {
      int? dueDay = 16,
      int cents = 4500,
      BudgetGroup group = BudgetGroup.bills,
      String? name,
    }) => Category(
      id: id,
      name: name ?? id,
      group: group,
      budgetCents: cents,
      icon: CategoryIcon.bill,
      dueDay: dueDay,
    );

    FinanceMonth monthOf(
      List<Category> categories, {
      DateTime? month,
      List<Transaction> transactions = const [],
      List<RepeatingEntry> repeating = const [],
    }) => FinanceMonth(
      month: month ?? DateTime(2026, 10),
      categories: categories,
      transactions: transactions,
      repeating: repeating,
    );

    List<String> due(FinanceMonth month, DateTime today) => [
      for (final d in month.dueItems(today)) d.id,
    ];

    final today = DateTime(2026, 10, 24);

    test('shows from 7 days before its day until the month ends', () {
      final month = monthOf([bill('a')]);
      expect(due(month, DateTime(2026, 10, 8)), isEmpty);
      expect(due(month, DateTime(2026, 10, 9)), ['bill:a']);
      expect(due(month, DateTime(2026, 10, 31)), ['bill:a']);
      final item = month.dueItems(today).single;
      expect(item.categoryId, 'a');
      expect(item.amountCents, 4500);
      expect(item.title, 'a');
      expect(item.repeat, isNull);
    });

    test('day 31 falls on the last day of a short month', () {
      final month = monthOf([bill('a', dueDay: 31)], month: DateTime(2026, 11));
      expect(due(month, DateTime(2026, 11, 22)), isEmpty);
      expect(month.dueItems(DateTime(2026, 11, 23)).single.day, 30);
    });

    test('is cleared by any entry in its category, whatever the amount', () {
      final month = monthOf(
        [bill('a')],
        transactions: [
          Transaction(id: 't', categoryId: 'a', amountCents: 1, date: today),
        ],
      );
      expect(due(month, today), isEmpty);
      expect(due(month.without({'t'}), today), ['bill:a']);
    });

    test('hides at \$0, with no day, and outside bills and debt', () {
      final month = monthOf([
        bill('zero', cents: 0),
        bill('noday', dueDay: null),
        bill('food', group: BudgetGroup.expenses),
        bill('save', group: BudgetGroup.savings),
        bill('loan', group: BudgetGroup.debt),
      ]);
      expect(due(month, today), ['bill:loan']);
    });

    test('is only in the current month', () {
      for (final m in [DateTime(2026, 9), DateTime(2026, 11)]) {
        expect(due(monthOf([bill('a')], month: m), today), isEmpty);
      }
    });

    test('is left to its category\'s repeats, and sorts among them', () {
      RepeatingEntry repeat(String id, String category, int day) =>
          RepeatingEntry(
            id: id,
            categoryId: category,
            amountCents: 100,
            note: id,
            dayOfMonth: day,
            startsMonth: DateTime(2026, 8),
          );
      final month = monthOf(
        [
          bill('own'),
          bill('b', dueDay: 5, name: 'beta'),
          bill('z', dueDay: 2, name: 'Zed'),
          bill('other', dueDay: null),
        ],
        repeating: [repeat('mine', 'own', 5), repeat('Alpha', 'other', 5)],
      );
      expect(due(month, today), ['bill:z', 'Alpha', 'bill:b', 'mine']);
    });
  });

  group('trouble order', () {
    FinanceMonth monthOf(Map<String, (int, int)> plan) => FinanceMonth(
      month: DateTime(2026, 10),
      categories: [
        for (final MapEntry(:key, :value) in plan.entries)
          Category(
            id: key,
            name: key,
            group: BudgetGroup.expenses,
            budgetCents: value.$1,
            icon: CategoryIcon.misc,
          ),
      ],
      transactions: [
        for (final MapEntry(:key, :value) in plan.entries)
          if (value.$2 > 0)
            Transaction(
              id: 't $key',
              categoryId: key,
              amountCents: value.$2,
              date: DateTime(2026, 10, 2),
            ),
      ],
    );

    List<String> names(List<Category> list) => [for (final c in list) c.name];

    test('over by dollars, then share; the rest by share, then left', () {
      final month = monthOf({
        'none': (0, 0),
        'idle': (500, 0),
        'half big': (1000, 500),
        'over small share': (2000, 2100),
        'half small': (200, 100),
        'full': (300, 300),
        'over big share': (100, 200),
        'over most': (1000, 1900),
        'no budget': (0, 100),
      });
      expect(names(month.expensesByTrouble), [
        'over most',
        'no budget',
        'over big share',
        'over small share',
        'full',
        'half small',
        'half big',
        'idle',
        'none',
      ]);
      expect(names(month.expensesOverFirst), [
        'over most',
        'no budget',
        'over big share',
        'over small share',
        'none',
        'idle',
        'half big',
        'half small',
        'full',
      ]);
    });

    test('full ties keep plan order', () {
      final month = monthOf({'b': (100, 50), 'a': (100, 50)});
      expect(names(month.expensesByTrouble), ['b', 'a']);
    });

    test('percent used rounds down', () {
      final month = monthOf({'most': (1000, 999), 'full': (100, 100)});
      final [most, full] = month.expenses;
      expect(month.usedPercent(most), 99);
      expect(month.usedPercent(full), 100);
      expect(month.overBudget, isEmpty);
    });
  });

  group('groups', () {
    test('sum the plan and what was logged', () {
      expect(demoMonth.plannedCents(BudgetGroup.bills), 78526);
      expect(dueMonth.loggedCents(BudgetGroup.bills), 52299);
      expect(dueMonth.loggedCents(BudgetGroup.savings), 25000);
      expect(dueMonth.unpaid(BudgetGroup.bills).map((c) => c.name), [
        'Car Insurance',
      ]);
      expect(demoMonth.unpaid(BudgetGroup.bills), isEmpty);
    });

    test('status says what is paid and what is still due', () {
      expect(
        groupStatus(dueMonth, BudgetGroup.bills),
        r'$522.99 paid this month · 1 still due',
      );
      expect(
        groupStatus(demoMonth, BudgetGroup.savings),
        r'$200.00 saved this month · all done',
      );
      expect(
        groupStatus(freshMonth, BudgetGroup.income),
        r'$0.00 in this month · $2,000.00 still expected',
      );
      expect(
        groupStatus(demoMonth, BudgetGroup.income),
        r'$2,000.00 in this month',
      );
    });
  });
}
