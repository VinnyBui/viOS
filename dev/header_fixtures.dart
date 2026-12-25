import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import 'finance_fixtures.dart';

FinanceMonth _month(List<(String, int, int)> plan, {int month = 10}) =>
    FinanceMonth(
      month: DateTime(2026, month),
      categories: [
        for (final (name, budget, _) in plan)
          Category(
            id: name,
            name: name,
            group: BudgetGroup.expenses,
            budgetCents: budget,
            icon: CategoryIcon.misc,
          ),
      ],
      transactions: [
        for (final (name, _, spent) in plan)
          if (spent > 0)
            Transaction(
              id: name,
              categoryId: name,
              amountCents: spent,
              date: DateTime(2026, month, 2),
            ),
      ],
    );

const _long = 'Groceries and household supplies for the whole apartment';
const _word = 'Supercalifragilisticexpialidocious';

/// Name, month, and the day it's looked at.
final headerCases = <(String, FinanceMonth, DateTime)>[
  ('worst', worstMonth, fixtureToday),
  (
    'huge',
    _month([
      (_word, 100, 99999999999),
      (_long, 99999999999, 12),
      for (var i = 0; i < 12; i++) ('Coffee $i', 100, 200),
    ]),
    fixtureToday,
  ),
  (
    'huge_left',
    _month([(_long, 99999999999, 11111111111), ('Misc', 99999999999, 0)]),
    fixtureToday,
  ),
  (
    'zero_budgets',
    _month([('Gifts', 0, 500), ('Misc', 0, 0), ('Coffee', 0, 0)]),
    fixtureToday,
  ),
  (
    'past_over',
    _month([(_long, 10000, 2000000), ('Coffee', 100, 200)], month: 9),
    fixtureToday,
  ),
  ('past_under', _month([(_long, 10000, 500)], month: 9), fixtureToday),
  (
    'nothing_spent',
    _month([('Coffee', 99999999999, 0), ('Misc', 0, 0)]),
    fixtureToday,
  ),
  ('last_day', _month([('Coffee', 10000, 9999)]), DateTime(2026, 10, 31)),
  (
    'mock',
    _month([
      ('Miscellaneous', 20000, 29000),
      ('Shopping', 15000, 23450),
      ('Transport', 12000, 19000),
      ('Groceries', 40000, 38000),
      ('Household', 10000, 9000),
    ]),
    DateTime(2026, 10, 24),
  ),
  (
    'nothing_over',
    _month([('Groceries', 40000, 34000), ('Misc', 25000, 0)]),
    DateTime(2026, 10, 24),
  ),
  ('at_budget', _month([('Coffee', 10000, 10000)]), DateTime(2026, 10, 30)),
];

const headerSizes = [
  ('390', Size(390, 844), 1.0),
  ('320', Size(320, 640), 1.0),
  ('320_130', Size(320, 640), 1.3),
  ('320_200', Size(320, 640), 2.0),
];

Widget headerApp(FinanceMonth month, DateTime today, double scale) {
  final container = ProviderContainer(
    overrides: [
      financeRepositoryProvider.overrideWithValue(
        FixtureFinanceRepository(month),
      ),
      todayProvider.overrideWithValue(today),
    ],
  );
  container.read(viewedMonthProvider.notifier).show(month.month);
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.night(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const FinanceHomeScreen(),
    ),
  );
}
