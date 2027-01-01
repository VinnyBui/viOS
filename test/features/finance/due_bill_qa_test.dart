import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/waiting_entries.dart';
import 'package:vi_os/features/finance/domain/budget_plan.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/presentation/budget_screen.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_fitness.dart';

class _Server extends FixtureFinanceRepository {
  _Server() : super(_bills);

  var offline = false;

  void _connect() {
    if (offline) throw const FinanceFailure('No connection.', offline: true);
  }

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    _connect();
    return super.loadMonth(month);
  }

  @override
  Future<void> addTransaction({
    required String id,
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
    String? location,
    bool everyMonth = false,
    List<ReceiptLine> items = const [],
    String? splitBillId,
    DateTime? savedAt,
  }) async {
    _connect();
    await super.addTransaction(
      id: id,
      categoryId: categoryId,
      amountCents: amountCents,
      date: date,
      savedAt: savedAt,
    );
  }

  @override
  Future<void> deleteTransaction(String id) async {
    _connect();
    await super.deleteTransaction(id);
  }
}

Category _category(String id, String name, BudgetGroup group, {int? dueDay}) =>
    Category(
      id: id,
      name: name,
      group: group,
      budgetCents: 6000,
      icon: CategoryIcon.bill,
      dueDay: dueDay,
    );

final _bills = FinanceMonth(
  month: DateTime(2026, 10),
  categories: [
    _category('net', 'Internet', BudgetGroup.bills, dueDay: 5),
    _category('water', 'Water', BudgetGroup.bills, dueDay: 8),
    _category('eat', 'Eat Out', BudgetGroup.expenses),
  ],
  transactions: const [],
);

Finder _log(String title) => find.bySemanticsLabel(RegExp('^Log $title,'));

Future<void> _openSheet(WidgetTester tester, String card) async {
  await tester.ensureVisible(find.text(card));
  await tester.pumpAndSettle();
  await tester.tap(find.text(card));
  await tester.pumpAndSettle();
}

Future<void> _closeSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
}

void main() {
  late _Server server;
  late ProviderContainer container;

  setUp(() {
    HomeSettle.played = true;
    server = _Server();
    container = ProviderContainer(
      overrides: [
        serverFinanceRepositoryProvider.overrideWithValue(server),
        financePhoneStoreProvider.overrideWithValue(MemoryFitnessStore()),
        fitnessUserIdProvider.overrideWithValue('owner'),
        todayProvider.overrideWithValue(fixtureToday),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.night(),
          home: const FinanceHomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> typed(String categoryId) => container
      .read(financeRepositoryProvider)
      .addTransaction(
        id: 'typed',
        categoryId: categoryId,
        amountCents: 100,
        date: fixtureToday,
      );

  testWidgets('no signal: a bill logged from the sheet stays logged', (
    tester,
  ) async {
    await pump(tester);
    server.offline = true;
    await _openSheet(tester, '2 due');
    await tester.tap(_log('Internet'));
    await tester.pumpAndSettle();
    expect(container.read(waitingEntriesProvider), hasLength(1));
    await _closeSheet(tester);
    await tester.pump(WaitingEntries.lateAfter);
    await tester.pumpAndSettle();

    await _openSheet(tester, '1 due');
    expect(_log('Water'), findsOneWidget);
    expect(_log('Internet'), findsNothing);
  });

  testWidgets('a waiting typed entry clears the bill in card and sheet', (
    tester,
  ) async {
    await pump(tester);
    server.offline = true;
    await typed('net');
    await tester.pump(WaitingEntries.lateAfter);
    await tester.pumpAndSettle();

    await _openSheet(tester, '1 due');
    expect(_log('Internet'), findsNothing);
  });

  testWidgets('a sent entry clears the bill; deleting it brings it back', (
    tester,
  ) async {
    await pump(tester);
    await typed('net');
    await tester.pumpAndSettle();
    expect(find.text('1 due'), findsOneWidget);

    await container.read(financeRepositoryProvider).deleteTransaction('typed');
    container.invalidate(financeMonthProvider);
    await tester.pumpAndSettle();
    expect(find.text('2 due'), findsOneWidget);
  });

  testWidgets('Undo from Home brings the last bill back', (tester) async {
    await pump(tester);
    await _openSheet(tester, '2 due');
    await tester.tap(_log('Internet'));
    await tester.pumpAndSettle();
    await tester.tap(_log('Water'));
    await tester.pumpAndSettle();
    expect(server.month.transactions, hasLength(2));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('1 due'), findsOneWidget);
  });

  testWidgets('the due day takes and gives back the keyboard', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          financeRepositoryProvider.overrideWithValue(
            FixtureFinanceRepository(
              emptyMonth,
              plan: BudgetPlan(month: DateTime(2026, 10), categories: const []),
            ),
          ),
          todayProvider.overrideWithValue(fixtureToday),
        ],
        child: MaterialApp(theme: AppTheme.night(), home: const BudgetScreen()),
      ),
    );
    await tester.pumpAndSettle();
    for (final finder in [find.text('Bills'), find.text('Add to Bills')]) {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
    TextField field(String label) =>
        tester.widget(find.widgetWithText(TextField, label));
    Future<void> toggle() async {
      await tester.ensureVisible(find.text('Every month'));
      await tester.tap(find.text('Every month'));
      await tester.pumpAndSettle();
    }

    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Every month')),
      isSemantics(
        label: 'Every month',
        hasToggledState: true,
        isToggled: false,
        hasTapAction: true,
        isEnabled: true,
      ),
    );
    for (var i = 0; i < 2; i++) {
      await toggle();
      expect(field('Due day').focusNode!.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);

      await toggle();
      expect(find.widgetWithText(TextField, 'Due day'), findsNothing);
      expect(field('Name').focusNode!.hasFocus, isTrue);
    }
    handle.dispose();
    await tester.pump(const Duration(seconds: 1));
  });
}
