import 'budget_plan.dart';
import 'finance_month.dart';

/// The two starter splits of income, in whole percents per out-group.
enum StarterSplit {
  fiftyThirtyTwenty({
    BudgetGroup.bills: 50,
    BudgetGroup.expenses: 30,
    BudgetGroup.savings: 20,
    BudgetGroup.debt: 0,
  }),
  seventyTwentyTen({
    BudgetGroup.bills: 40,
    BudgetGroup.expenses: 30,
    BudgetGroup.savings: 20,
    BudgetGroup.debt: 10,
  });

  const StarterSplit(this.percents);

  final Map<BudgetGroup, int> percents;
}

/// Each out-group's share of [incomeCents], rounded down. Leftover cents go
/// to Expenses, so the shares add up to the income exactly when [percents]
/// add up to 100. Groups missing from [percents] get 0.
Map<BudgetGroup, int> splitCents(
  int incomeCents,
  Map<BudgetGroup, int> percents,
) {
  final cents = {
    for (final g in BudgetPlan.outGroups)
      g: incomeCents * (percents[g] ?? 0) ~/ 100,
  };
  final total = percents.values.fold(0, (s, p) => s + p);
  if (total == 100) {
    final left = incomeCents - cents.values.fold<int>(0, (s, c) => s + c);
    cents[BudgetGroup.expenses] = cents[BudgetGroup.expenses]! + left;
  }
  return cents;
}

/// New categories for a first budget: one per group, named after it.
/// Income is skipped at 0; an out-group is skipped at 0 except Expenses,
/// which is always created so Home and New entry work.
List<PlanEdit> starterEdits(int incomeCents, Map<BudgetGroup, int> cents) {
  final categories = <PlanCategory>[
    if (incomeCents > 0)
      PlanCategory(
        group: BudgetGroup.income,
        name: 'Income',
        icon: CategoryIcon.pay,
        amountCents: incomeCents,
      ),
    for (final (group, name, icon) in [
      (BudgetGroup.bills, 'Bills', CategoryIcon.bill),
      (BudgetGroup.expenses, 'Expenses', CategoryIcon.misc),
      (BudgetGroup.savings, 'Savings', CategoryIcon.savings),
      (BudgetGroup.debt, 'Debt', CategoryIcon.loan),
    ])
      if ((cents[group] ?? 0) > 0 || group == BudgetGroup.expenses)
        PlanCategory(
          group: group,
          name: name,
          icon: icon,
          amountCents: cents[group] ?? 0,
        ),
  ];
  return [
    for (final c in categories)
      PlanEdit(
        category: c,
        sortOrder: 1,
        detailsChanged: true,
        budgetChanged: true,
      ),
  ];
}
