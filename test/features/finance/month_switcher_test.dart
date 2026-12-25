import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/widgets/skeleton.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/add_transaction_screen.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';
import 'package:vi_os/features/finance/presentation/month_switcher.dart';

import '../../../dev/finance_fixtures.dart';

// fixtureToday is 24 Oct 2026.
final _september = FinanceMonth(
  month: DateTime(2026, 9),
  categories: demoMonth.categories,
  transactions: const [],
);

Future<ProviderContainer> _pump(
  WidgetTester tester,
  Widget screen, {
  DateTime? viewed,
  Size size = const Size(390, 844),
  double textScale = 1,
  FinanceMonth? september,
  FinanceRepository? repository,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      financeRepositoryProvider.overrideWithValue(
        repository ??
            FixtureFinanceRepository(
              demoMonth,
              firstMonth: DateTime(2025, 11),
              others: {DateTime(2026, 9): september ?? _september},
            ),
      ),
      todayProvider.overrideWithValue(fixtureToday),
    ],
  );
  addTearDown(container.dispose);
  if (viewed != null) {
    container.read(viewedMonthProvider.notifier).show(viewed);
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.night(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

class _SlowFirstMonth extends FixtureFinanceRepository {
  _SlowFirstMonth() : super(demoMonth, firstMonth: DateTime(2025, 11));

  final gate = Completer<void>();

  @override
  Future<DateTime?> firstDataMonth() async {
    await gate.future;
    return super.firstDataMonth();
  }
}

Color? _pillColor(WidgetTester tester) {
  final pill = tester.widget<Container>(
    find
        .descendant(
          of: find.byType(MonthPill),
          matching: find.byType(Container),
        )
        .last,
  );
  return (pill.decoration! as ShapeDecoration).color;
}

void main() {
  testWidgets('Home on a past month reads as closed, with a way back', (
    tester,
  ) async {
    await _pump(tester, const FinanceHomeScreen());

    await tester.tap(find.byType(MonthPill));
    await tester.pumpAndSettle();
    await tester.tap(find.text('September 2026'));
    await tester.pumpAndSettle();

    expect(find.text('Sep 2026'), findsOneWidget);
    expect(find.text('Past month'), findsOneWidget);
    expect(find.text('Unspent'), findsOneWidget);
    expect(find.text('0 in September'), findsOneWidget);
    expect(find.text('Nothing logged in September.'), findsOneWidget);
    expect(find.textContaining('to go'), findsNothing);

    await tester.tap(find.text('Back to October'));
    await tester.pumpAndSettle();
    expect(find.textContaining('left overall'), findsOneWidget);
    expect(find.text('Past month'), findsNothing);
  });

  testWidgets('a past month words an overspent category as ended', (
    tester,
  ) async {
    await _pump(
      tester,
      const FinanceHomeScreen(),
      viewed: DateTime(2026, 9),
      september: FinanceMonth(
        month: DateTime(2026, 9),
        categories: demoMonth.categories,
        transactions: [
          Transaction(
            id: 's1',
            categoryId: demoMonth.expenses.first.id,
            amountCents: demoMonth.expenses.first.budgetCents + 6410,
            date: DateTime(2026, 9, 3),
          ),
        ],
      ),
    );

    expect(
      find.textContaining('${demoMonth.expenses.first.name} ended'),
      findsOneWidget,
    );
    expect(find.textContaining('unspent'), findsOneWidget);
    expect(find.textContaining('to go'), findsNothing);
  });

  testWidgets('a past month over overall has no days', (tester) async {
    final budget = demoMonth.expenses.fold(0, (s, c) => s + c.budgetCents);
    await _pump(
      tester,
      const FinanceHomeScreen(),
      viewed: DateTime(2026, 9),
      september: FinanceMonth(
        month: DateTime(2026, 9),
        categories: demoMonth.categories,
        transactions: [
          Transaction(
            id: 's1',
            categoryId: demoMonth.expenses.first.id,
            amountCents: budget + 6410,
            date: DateTime(2026, 9, 3),
          ),
        ],
      ),
    );

    expect(find.text(r'$64.10 over overall'), findsOneWidget);
  });

  testWidgets('an entry from a past month is dated its last day', (
    tester,
  ) async {
    await _pump(
      tester,
      const AddTransactionScreen(),
      viewed: DateTime(2026, 9),
    );
    expect(find.text('Wed 30 Sep'), findsOneWidget);
    expect(find.textContaining('in September'), findsOneWidget);
  });

  testWidgets("a day in a month without the category won't save", (
    tester,
  ) async {
    final newer = demoMonth.expenses.first;
    await _pump(
      tester,
      AddTransactionScreen(initialCategoryId: newer.id),
      september: FinanceMonth(
        month: DateTime(2026, 9),
        categories: [
          for (final c in demoMonth.categories)
            if (c.id != newer.id) c,
        ],
        transactions: const [],
      ),
    );
    await tester.tap(find.text('5'));
    await tester.tap(find.bySemanticsLabel(RegExp('^Date, ')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    if (find.text('OK').evaluate().isNotEmpty) {
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    expect(
      find.text("${newer.name} isn't in September's budget. Pick another."),
      findsOneWidget,
    );
  });

  testWidgets('an entry for a month over two years old can change its day', (
    tester,
  ) async {
    await _pump(
      tester,
      const AddTransactionScreen(),
      viewed: DateTime(2023, 5),
    );
    await tester.tap(find.bySemanticsLabel(RegExp('^Date, ')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sheet and past row fit at 320dp and 200% text', (
    tester,
  ) async {
    await _pump(
      tester,
      const FinanceHomeScreen(),
      viewed: DateTime(2026, 9),
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(MonthPill));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('September 2026'), findsOneWidget);
  });

  testWidgets('a pick shows before the sheet closes, and so does going back', (
    tester,
  ) async {
    var ticks = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') ticks++;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final container = await _pump(tester, const FinanceHomeScreen());

    await tester.tap(find.byType(MonthPill));
    await tester.pumpAndSettle();
    await tester.tap(find.text('September 2026'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Choose a month'), findsOneWidget);
    expect(container.read(viewedMonthProvider), DateTime(2026, 10));
    expect(ticks, 1);

    await tester.pumpAndSettle();
    expect(find.text('Choose a month'), findsNothing);
    expect(container.read(viewedMonthProvider), DateTime(2026, 9));

    expect(_pillColor(tester), AppColors.ink);

    await tester.tap(find.text('Back to October'));
    await tester.pumpAndSettle();
    expect(_pillColor(tester), NightColors.card);
    expect(ticks, 2);
  });

  testWidgets('a sheet dismissed mid-pick changes nothing', (tester) async {
    final container = await _pump(tester, const FinanceHomeScreen());
    await tester.tap(find.byType(MonthPill));
    await tester.pumpAndSettle();
    await tester.tap(find.text('September 2026'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(container.read(viewedMonthProvider), DateTime(2026, 10));
    expect(find.byType(FinanceHomeScreen), findsOneWidget);
  });

  testWidgets(
    'the sheet shows a skeleton, then the whole list, never one row',
    (tester) async {
      final repo = _SlowFirstMonth();
      await _pump(tester, const FinanceHomeScreen(), repository: repo);

      await tester.tap(find.byType(MonthPill));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Choose a month'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Skeleton),
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Loading months'), findsOneWidget);
      expect(find.text('October 2026'), findsNothing);

      repo.gate.complete();
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Skeleton),
        ),
        findsNothing,
      );
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.text('September 2026'), findsOneWidget);
      expect(find.text('August 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
