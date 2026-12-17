import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/budget_plan.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/starter_budget.dart';

int _sum(Map<BudgetGroup, int> m) => m.values.fold(0, (s, c) => s + c);

void main() {
  test('50/30/20 on \$4,200.00', () {
    final c = splitCents(420000, StarterSplit.fiftyThirtyTwenty.percents);
    expect(c[BudgetGroup.bills], 210000);
    expect(c[BudgetGroup.expenses], 126000);
    expect(c[BudgetGroup.savings], 84000);
    expect(c[BudgetGroup.debt], 0);
    expect(_sum(c), 420000);
  });

  test('70/20/10 on \$4,200.00', () {
    final c = splitCents(420000, StarterSplit.seventyTwentyTen.percents);
    expect(c[BudgetGroup.bills], 168000);
    expect(c[BudgetGroup.expenses], 126000);
    expect(c[BudgetGroup.savings], 84000);
    expect(c[BudgetGroup.debt], 42000);
    expect(_sum(c), 420000);
  });

  test('odd cents round down; the rest goes to Expenses', () {
    for (final split in StarterSplit.values) {
      final c = splitCents(1248051, split.percents);
      expect(_sum(c), 1248051);
      expect(c[BudgetGroup.savings], 249610);
    }
    final c = splitCents(1248051, StarterSplit.fiftyThirtyTwenty.percents);
    expect(c[BudgetGroup.bills], 624025);
    expect(c[BudgetGroup.expenses], 374415 + 1);
  });

  test('zero income gives zeros and no Income category', () {
    final c = splitCents(0, StarterSplit.fiftyThirtyTwenty.percents);
    expect(_sum(c), 0);
    final edits = starterEdits(0, c);
    expect([for (final e in edits) e.category.name], ['Expenses']);
  });

  test('a group at 0% gets no category, except Expenses', () {
    final c = splitCents(420000, {
      BudgetGroup.bills: 80,
      BudgetGroup.expenses: 0,
      BudgetGroup.savings: 20,
    });
    final names = [for (final e in starterEdits(420000, c)) e.category.name];
    expect(names, ['Income', 'Bills', 'Expenses', 'Savings']);
    expect(c[BudgetGroup.debt], 0);
  });

  test('percents under 100 leave the rest unassigned', () {
    final c = splitCents(100000, {BudgetGroup.bills: 40});
    expect(_sum(c), 40000);
  });

  test('edits are new categories named after their group', () {
    final edits = starterEdits(
      420000,
      splitCents(420000, StarterSplit.seventyTwentyTen.percents),
    );
    expect(
      [for (final e in edits) e.category.name],
      ['Income', 'Bills', 'Expenses', 'Savings', 'Debt'],
    );
    expect(
      [for (final e in edits) e.category.icon],
      [
        CategoryIcon.pay,
        CategoryIcon.bill,
        CategoryIcon.misc,
        CategoryIcon.savings,
        CategoryIcon.loan,
      ],
    );
    for (final e in edits) {
      expect(e.category.id, isNull);
      expect(e.sortOrder, 1);
      expect(e.detailsChanged && e.budgetChanged, isTrue);
    }
    final plan = BudgetPlan(
      month: DateTime(2026, 12),
      categories: [for (final e in edits) e.category],
    );
    expect(plan.leftToAssignCents, 0);
  });
}
