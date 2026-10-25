import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/budget_plan.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/money.dart';

PlanCategory _c(
  String id,
  BudgetGroup group,
  int cents, {
  String? name,
  int? due,
}) => PlanCategory(
  id: id,
  group: group,
  name: name ?? id,
  icon: CategoryIcon.misc,
  amountCents: cents,
  dueDay: due,
);

final _saved = BudgetPlan(
  month: DateTime(2026, 10, 9),
  categories: [
    _c('pay', BudgetGroup.income, 200000),
    _c('roth', BudgetGroup.savings, 20000),
    _c('claude', BudgetGroup.bills, 2000, due: 1),
    _c('car', BudgetGroup.bills, 50000, due: 11),
    _c('eat', BudgetGroup.expenses, 30000),
    _c('misc', BudgetGroup.expenses, 5000),
  ],
);

BudgetPlan _draft(List<PlanCategory> Function(List<PlanCategory>) change) =>
    BudgetPlan(month: _saved.month, categories: change([..._saved.categories]));

void main() {
  test('totals and what is left to assign', () {
    expect(_saved.month, DateTime(2026, 10));
    expect(_saved.incomeCents, 200000);
    expect(_saved.groupCents(BudgetGroup.bills), 52000);
    expect(_saved.plannedCents, 107000);
    expect(_saved.leftToAssignCents, 93000);
  });

  test('removed categories leave the totals', () {
    final plan = _draft((l) => l..[3] = l[3].copyWith(removed: true));
    expect(plan.groupCents(BudgetGroup.bills), 2000);
    expect(plan.inGroup(BudgetGroup.bills).map((c) => c.id), ['claude']);
  });

  group('planEdits', () {
    test('nothing changed, nothing to send', () {
      expect(planEdits(_saved, _draft((l) => l)), isEmpty);
    });

    test('a new amount is a budget change only', () {
      final edits = planEdits(
        _saved,
        _draft((l) => l..[3] = l[3].copyWith(amountCents: 45000)),
      );
      expect(edits, hasLength(1));
      expect(edits.single.category.id, 'car');
      expect(edits.single.budgetChanged, isTrue);
      expect(edits.single.detailsChanged, isFalse);
      expect(edits.single.sortOrder, 2);
    });

    test('a rename is a details change only', () {
      final edits = planEdits(
        _saved,
        _draft((l) => l..[4] = l[4].copyWith(name: 'Eating out')),
      );
      expect(edits.single.detailsChanged, isTrue);
      expect(edits.single.budgetChanged, isFalse);
    });

    test('clearing a due day is a budget change', () {
      final edits = planEdits(
        _saved,
        _draft((l) => l..[2] = l[2].copyWith(dueDay: () => null)),
      );
      expect(edits.single.category.dueDay, isNull);
      expect(edits.single.budgetChanged, isTrue);
    });

    test('reordering sends each moved category with its new place', () {
      final edits = planEdits(
        _saved,
        _draft((l) => [l[0], l[1], l[3], l[2], l[4], l[5]]),
      );
      expect(
        [for (final e in edits) (e.category.id, e.sortOrder)],
        [('car', 1), ('claude', 2)],
      );
      expect(edits.every((e) => e.detailsChanged && !e.budgetChanged), isTrue);
    });

    test('a new category sends everything', () {
      const gym = PlanCategory(
        group: BudgetGroup.expenses,
        name: 'Gym',
        icon: CategoryIcon.misc,
        amountCents: 3000,
      );
      final edits = planEdits(_saved, _draft((l) => [...l, gym]));
      expect(edits.single.category, same(gym));
      expect(edits.single.sortOrder, 3);
      expect(edits.single.detailsChanged && edits.single.budgetChanged, isTrue);
    });

    test('a removed category is sent as removed; an unsaved one is not', () {
      final edits = planEdits(
        _saved,
        _draft(
          (l) => [
            ...l..[5] = l[5].copyWith(removed: true),
            const PlanCategory(
              group: BudgetGroup.debt,
              name: 'Loan',
              icon: CategoryIcon.loan,
              amountCents: 1,
              removed: true,
            ),
          ],
        ),
      );
      expect(edits.single.category.id, 'misc');
      expect(edits.single.category.removed, isTrue);
      expect(edits.single.budgetChanged, isTrue);
    });
  });

  group('parseMoney', () {
    test('reads what people type', () {
      expect(parseMoney('120'), 12000);
      expect(parseMoney('45.5'), 4550);
      expect(parseMoney(r' $1,234.56 '), 123456);
      expect(parseMoney('.99'), 99);
      expect(parseMoney('0'), 0);
      expect(parseMoney('99999.99'), 9999999);
    });

    test('rejects what is not an amount', () {
      for (final text in ['', '.', 'abc', '1.234', '1.2.3', '100000', '-5']) {
        expect(parseMoney(text), isNull, reason: text);
      }
    });

    test('moneyInput types it back', () {
      expect(moneyInput(12000), '120');
      expect(moneyInput(26227), '262.27');
      expect(moneyInput(299), '2.99');
      expect(moneyInput(5), '0.05');
    });
  });
}
