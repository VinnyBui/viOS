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

  group('monthSummary', () {
    test('names the one category that is over', () {
      expect(
        monthSummary(demoMonth, fixtureToday),
        r'7 days to go. Eat Out is $18.40 over, the rest is on track.',
      );
    });

    test('says when everything is on track', () {
      expect(
        monthSummary(freshMonth, DateTime(2026, 10, 30)),
        '1 day to go. Everything is on track.',
      );
    });

    test('counts several over and the last day', () {
      expect(
        monthSummary(worstMonth, DateTime(2026, 10, 31)),
        'Last day of the month. 4 categories are over budget.',
      );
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
