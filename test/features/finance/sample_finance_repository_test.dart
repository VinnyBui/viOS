import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/data/sample_finance_repository.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';

void main() {
  final now = DateTime(2026, 12, 17);

  test('builds a month with no Supabase client', () async {
    final repo = SampleFinanceRepository(now: now);
    final month = await repo.loadMonth(now);
    expect(month.hasBudget, isTrue);
    expect(month.plannedCents(BudgetGroup.income), 420000);
    expect(month.transactions.length, greaterThanOrEqualTo(8));
    expect(month.leftToSpendCents, greaterThan(0));
    expect(await repo.firstDataMonth(), DateTime(2026, 12));
  });

  test('uses the amounts it is given', () async {
    final repo = SampleFinanceRepository(
      incomeCents: 100000,
      groupCents: {BudgetGroup.expenses: 40000, BudgetGroup.bills: 60000},
      now: now,
    );
    final month = await repo.loadMonth(now);
    expect(month.plannedCents(BudgetGroup.expenses), 40000);
    expect(month.plannedCents(BudgetGroup.bills), 60000);
  });

  test('writes change nothing', () async {
    final repo = SampleFinanceRepository(now: now);
    final before = await repo.loadMonth(now);
    await repo.deleteTransaction(before.transactions.first.id);
    await repo.addTransaction(
      id: 'new',
      categoryId: before.categories.first.id,
      amountCents: 100,
      date: now,
    );
    final plan = await repo.loadPlan(now);
    await repo.savePlan(now, []);
    final after = await repo.loadMonth(now);
    expect(after.transactions.length, before.transactions.length);
    expect(plan.isEmpty, isFalse);
  });

  test('has no repeats, and ignores the repeat writes', () async {
    final repo = SampleFinanceRepository(now: now);
    await repo.addTransaction(
      id: 'new',
      categoryId: 'sample-c0',
      amountCents: 100,
      date: now,
      everyMonth: true,
    );
    await repo.startRepeating('sample-t0');
    final month = await repo.loadMonth(now);
    expect(month.repeating, isEmpty);
    expect(month.dueRepeats(now), isEmpty);
    expect(await repo.newestRepeatLog('x'), isNull);
  });

  test('has six months of sample spending', () async {
    final history = await SampleFinanceRepository(now: now).loadHistory(now);
    expect(history.monthly(6), hasLength(6));
    expect(history.comparison(history.thisMonth), isNotNull);
  });

  test('other months are empty', () async {
    final repo = SampleFinanceRepository(now: now);
    expect((await repo.loadMonth(DateTime(2026, 11))).transactions, isEmpty);
  });
}
