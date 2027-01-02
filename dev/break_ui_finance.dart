// Dev-only harness: the real finance home, add, entry and budget screens against
// demo and worst-case data.
//
//   flutter run -t dev/break_ui_finance.dart
//
// The data enters where production data will: through the repository the
// screen reads. Never built into the APK.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/core/router/sheet_page.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/add_transaction_screen.dart';
import 'package:vi_os/features/finance/presentation/budget_screen.dart';
import 'package:vi_os/features/finance/presentation/entry_sheet.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import 'finance_fixtures.dart';

final _repository = FixtureFinanceRepository(demoMonth, firstMonth: _lastYear);

/// How far back the month sheet goes. Past months serve the same data.
final _lastYear = DateTime(fixtureToday.year - 1, fixtureToday.month);

final _scenarios = <String, void Function()>{
  'Demo': () => _set(demoMonth),
  'Worst case': () => _set(worstMonth),
  'Worst groups': () => _set(worstGroupsMonth),
  'Nothing logged': () => _set(freshMonth),
  'No budget': () => _set(emptyMonth),
  'Worst budget plan': () {
    _set(demoMonth);
    _repository.plan = worstPlan;
  },
  'Error': () => _repository.failWith =
      'No connection. Check your internet and try again.',
  // Pick a past month from the pill to see any of these as a closed month.
  'Ten years of months': () {
    _set(worstMonth);
    _repository.firstMonth = DateTime(fixtureToday.year - 10);
  },
  'One month only': () {
    _set(freshMonth);
    _repository.firstMonth = null;
  },
  'Save fails': () => _repository.saveFailsWith =
      'No connection. Check your internet and try again.',
  // Starts the app over with loads held, so the skeletons show. A refresh
  // keeps the last data on screen, so only a cold start shows them.
  'Slow load': () => _slow(demoMonth),
  'Slow, worst case': () => _slow(worstMonth),
  'Slow, no budget': () => _slow(emptyMonth),
  'Slow, then error': () => _slow(
    demoMonth,
    failWith: 'No connection. Check your internet and try again.',
  ),
  'Never loads': () {
    _set(demoMonth);
    _repository.hold = Completer<void>().future;
    _generation.value++;
  },
};

void _slow(FinanceMonth month, {String? failWith}) {
  _set(month);
  _repository
    ..failWith = failWith
    ..hold = Future.delayed(const Duration(seconds: 3));
  _generation.value++;
}

void _set(FinanceMonth month) {
  _repository
    ..failWith = null
    ..saveFailsWith = null
    ..plan = null
    ..hold = null
    ..firstMonth = _lastYear
    ..month = month;
}

/// Bumped to throw away every provider and load from scratch.
final _generation = ValueNotifier(0);

final _router = GoRouter(
  initialLocation: Routes.finance,
  routes: [
    GoRoute(
      path: Routes.finance,
      builder: (_, _) => const FinanceHomeScreen(),
      routes: [
        GoRoute(
          path: 'add',
          builder: (_, state) => AddTransactionScreen(
            initialCategoryId: state.uri.queryParameters['category'],
          ),
        ),
        GoRoute(
          path: 'entry',
          pageBuilder: (_, state) => SheetPage<Transaction>(
            key: state.pageKey,
            theme: AppTheme.night(),
            child: EntrySheet(transaction: state.extra! as Transaction),
          ),
        ),
      ],
    ),
    GoRoute(path: Routes.budget, builder: (_, _) => const BudgetScreen()),
  ],
);

final _scenario = ValueNotifier('Demo');

void main() {
  runApp(
    ValueListenableBuilder(
      valueListenable: _generation,
      builder: (context, generation, _) => ProviderScope(
        key: ValueKey(generation),
        overrides: [
          financeRepositoryProvider.overrideWithValue(_repository),
          todayProvider.overrideWithValue(fixtureToday),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.night(),
          routerConfig: _router,
          builder: (context, child) => Stack(
            children: [
              child!,
              const Positioned(
                left: 0,
                right: 0,
                bottom: 4,
                child: Center(child: _Toggle()),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Plain dev chrome, deliberately outside the design under test.
class _Toggle extends ConsumerWidget {
  const _Toggle();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder(
      valueListenable: _scenario,
      builder: (context, current, _) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color(0xFFDDDDDD),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (final name in _scenarios.keys)
              GestureDetector(
                onTap: () {
                  _scenario.value = name;
                  _scenarios[name]!();
                  ref.invalidate(financeMonthProvider);
                  ref.invalidate(budgetPlanProvider);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: name == current ? Colors.white : null,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 11,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
