import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import '../../../dev/finance_fixtures.dart';

const _categories = [
  Category(
    id: 'home',
    name: 'Housing',
    group: BudgetGroup.bills,
    budgetCents: 200000,
    icon: CategoryIcon.home,
  ),
  Category(
    id: 'eat',
    name: 'Eat Out',
    group: BudgetGroup.expenses,
    budgetCents: 30000,
    icon: CategoryIcon.food,
  ),
  Category(
    id: 'pay',
    name: 'Paychecks',
    group: BudgetGroup.income,
    budgetCents: 200000,
    icon: CategoryIcon.pay,
  ),
];

RepeatingEntry _repeat(
  String id,
  String title,
  int cents, {
  String category = 'home',
  int day = 1,
}) => RepeatingEntry(
  id: id,
  categoryId: category,
  amountCents: cents,
  note: title,
  dayOfMonth: day,
  startsMonth: DateTime(2026, 8),
);

final _rent = _repeat('rent', 'Rent', 145000);
final _phone = _repeat('phone', 'Phone', 4500, day: 5);
final _pay = _repeat('wage', 'Wage', 100000, category: 'pay', day: 25);

FinanceMonth _month(List<RepeatingEntry> repeating, {int month = 10}) =>
    FinanceMonth(
      month: DateTime(2026, month),
      categories: _categories,
      transactions: const [],
      repeating: repeating,
    );

/// Holds each log until [gate] is done, and counts them.
class _Slow extends FixtureFinanceRepository {
  _Slow(super.month);

  final gate = Completer<void>();
  int calls = 0;

  @override
  Future<Transaction?> logRepeat(
    RepeatingEntry repeat,
    DateTime date, {
    required String title,
  }) async {
    calls++;
    await gate.future;
    return super.logRepeat(repeat, date, title: title);
  }
}

/// The month was logged somewhere else first.
class _Already extends FixtureFinanceRepository {
  _Already(super.month);

  @override
  Future<Transaction?> logRepeat(
    RepeatingEntry repeat,
    DateTime date, {
    required String title,
  }) async {
    stopped.add(repeat.id);
    return null;
  }
}

Future<void> _pump(
  WidgetTester tester,
  FixtureFinanceRepository repository, {
  Size size = const Size(390, 844),
  double textScale = 1,
  DateTime? viewed,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      financeRepositoryProvider.overrideWithValue(repository),
      todayProvider.overrideWithValue(fixtureToday),
    ],
  );
  addTearDown(container.dispose);
  if (viewed != null) {
    container.listen(viewedMonthProvider, (_, _) {});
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
        home: const FinanceHomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openSheet(WidgetTester tester, String card) async {
  await tester.ensureVisible(find.text(card));
  await tester.pumpAndSettle();
  await tester.tap(find.text(card));
  await tester.pumpAndSettle();
}

Finder _log(String title) => find.bySemanticsLabel(RegExp('^Log $title,'));

/// The first save lands but its reply is lost.
class _LostReply extends FixtureFinanceRepository {
  _LostReply(super.month);

  final ids = <String>[];
  Completer<void>? gate;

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
    ids.add(id);
    await gate?.future;
    await super.addTransaction(
      id: id,
      categoryId: categoryId,
      amountCents: amountCents,
      date: date,
      savedAt: savedAt,
    );
    if (ids.length == 1 && gate == null) {
      throw const FinanceFailure("Couldn't save it. Try again.");
    }
  }
}

FinanceMonth _bills() => FinanceMonth(
  month: DateTime(2026, 10),
  categories: const [
    Category(
      id: 'net',
      name: 'Internet',
      group: BudgetGroup.bills,
      budgetCents: 6000,
      icon: CategoryIcon.bill,
      dueDay: 5,
    ),
    Category(
      id: 'loan',
      name: 'Car Loan',
      group: BudgetGroup.debt,
      budgetCents: 4500,
      icon: CategoryIcon.loan,
      dueDay: 8,
    ),
    // Home lists what's due only once there's an expense budget.
    Category(
      id: 'eat',
      name: 'Eat Out',
      group: BudgetGroup.expenses,
      budgetCents: 30000,
      icon: CategoryIcon.food,
    ),
  ],
  transactions: const [],
);

void main() {
  testWidgets('a bill is logged for its plan today, and Undo removes it', (
    tester,
  ) async {
    final repository = FixtureFinanceRepository(_bills());
    await _pump(tester, repository);
    await _openSheet(tester, '2 due');
    expect(find.text('Bills · Due the 5th'), findsOneWidget);
    expect(find.text('Debt · Due the 8th'), findsOneWidget);

    await tester.tap(_log('Internet'));
    await tester.pumpAndSettle();
    final entry = repository.month.transactions.single;
    expect(entry.categoryId, 'net');
    expect(entry.amountCents, 6000);
    expect(entry.date, DateTime(2026, 10, 24));
    expect(entry.note, '');
    expect(find.text(r'Logged $60.00 · Internet'), findsOneWidget);
    expect(_log('Internet'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repository.month.transactions, isEmpty);
    expect(_log('Internet'), findsOneWidget);
  });

  testWidgets('trying a bill again after a failure reuses the id', (
    tester,
  ) async {
    final repository = _LostReply(_bills());
    await _pump(tester, repository);
    await _openSheet(tester, '2 due');
    await tester.tap(_log('Internet'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't save it. Try again."), findsOneWidget);

    await tester.tap(_log('Internet'));
    await tester.pumpAndSettle();
    expect(repository.ids, hasLength(2));
    expect(repository.ids.toSet(), hasLength(1));
    expect(repository.month.transactions, hasLength(1));
  });

  testWidgets('a double tap on a bill adds one', (tester) async {
    final repository = _LostReply(_bills())..gate = Completer<void>();
    await _pump(tester, repository);
    await _openSheet(tester, '2 due');
    await tester.tap(_log('Internet'));
    await tester.pump();
    await tester.tap(_log('Internet'), warnIfMissed: false);
    repository.gate!.complete();
    await tester.pumpAndSettle();
    expect(repository.ids, hasLength(1));
    expect(repository.month.transactions, hasLength(1));
  });

  testWidgets('the card counts and totals money going out', (tester) async {
    await _pump(tester, FixtureFinanceRepository(_month([_rent, _phone])));
    expect(find.text('2 due'), findsOneWidget);
    expect(find.text(r'$1,495.00'), findsOneWidget);
  });

  testWidgets('income only is expected', (tester) async {
    await _pump(tester, FixtureFinanceRepository(_month([_pay])));
    expect(find.text('1 expected'), findsOneWidget);
    expect(find.text(r'$1,000.00'), findsWidgets);
    await _openSheet(tester, '1 expected');
    expect(find.text('Paychecks · Expected the 25th'), findsOneWidget);
  });

  testWidgets('mixed: income is counted apart and left out of the total', (
    tester,
  ) async {
    await _pump(
      tester,
      FixtureFinanceRepository(_month([_rent, _phone, _pay])),
    );
    expect(find.text('2 due · 1 expected'), findsOneWidget);
    expect(find.text(r'$1,495.00'), findsOneWidget);
  });

  testWidgets('a past month says not logged, and dates the log to the day', (
    tester,
  ) async {
    final repository = FixtureFinanceRepository(
      _month([_rent, _phone, _pay], month: 9),
    );
    await _pump(tester, repository, viewed: DateTime(2026, 9));
    expect(find.text('3 not logged'), findsOneWidget);
    expect(find.text(r'$1,495.00'), findsOneWidget);
    await _openSheet(tester, '3 not logged');
    expect(find.text('Not logged in September'), findsOneWidget);
    expect(find.text('Housing · Not logged'), findsNWidgets(2));
    await tester.tap(_log('Phone'));
    await tester.pumpAndSettle();
    expect(repository.month.transactions.single.date, DateTime(2026, 9, 5));
  });

  testWidgets('no card when nothing is due', (tester) async {
    await _pump(tester, FixtureFinanceRepository(_month(const [])));
    expect(find.byIcon(Icons.repeat), findsNothing);
  });

  testWidgets('logging one keeps the sheet, and Undo there brings it back', (
    tester,
  ) async {
    final repository = FixtureFinanceRepository(_month([_rent, _phone]));
    await _pump(tester, repository);
    await _openSheet(tester, '2 due');
    expect(find.text('Due in October'), findsOneWidget);
    expect(find.text('Housing · Due the 1st'), findsOneWidget);

    await tester.tap(_log('Rent'));
    await tester.pumpAndSettle();
    expect(repository.month.transactions.single.date, DateTime(2026, 10, 24));
    expect(find.text(r'Logged $1,450.00 · Rent'), findsOneWidget);
    expect(_log('Rent'), findsNothing);
    expect(_log('Phone'), findsOneWidget);
    // The message sits below the last button, never over it.
    expect(
      tester.getRect(find.byType(SnackBar)).top,
      greaterThanOrEqualTo(tester.getRect(_log('Phone')).bottom),
    );

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repository.month.transactions, isEmpty);
    expect(_log('Rent'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the message in the sheet goes on its own', (tester) async {
    await _pump(tester, FixtureFinanceRepository(_month([_rent, _phone])));
    await _openSheet(tester, '2 due');
    await tester.tap(_log('Rent'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('logging the last closes the sheet, with Undo on Home', (
    tester,
  ) async {
    final repository = FixtureFinanceRepository(_month([_rent]));
    await _pump(tester, repository);
    await _openSheet(tester, '1 due');
    await tester.tap(_log('Rent'));
    await tester.pumpAndSettle();

    expect(find.text('Due in October'), findsNothing);
    expect(find.text('1 due'), findsNothing);
    expect(find.text(r'Logged $1,450.00 · Rent'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repository.month.transactions, isEmpty);
    expect(find.text('1 due'), findsOneWidget);
  });

  testWidgets('a failed log keeps the row and says why', (tester) async {
    final repository = FixtureFinanceRepository(_month([_rent]))
      ..saveFailsWith = "Couldn't log Rent. Try again.";
    await _pump(tester, repository);
    await _openSheet(tester, '1 due');
    await tester.tap(_log('Rent'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't log Rent. Try again."), findsOneWidget);
    expect(_log('Rent'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);

    repository.saveFailsWith = null;
    await tester.tap(_log('Rent'));
    await tester.pumpAndSettle();
    expect(repository.month.transactions, hasLength(1));
  });

  testWidgets('already logged just refreshes', (tester) async {
    await _pump(tester, _Already(_month([_rent])));
    await _openSheet(tester, '1 due');
    await tester.tap(_log('Rent'));
    await tester.pumpAndSettle();
    expect(find.text('Due in October'), findsNothing);
    expect(find.text('1 due'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a double tap logs once', (tester) async {
    final repository = _Slow(_month([_rent, _phone]));
    await _pump(tester, repository);
    await _openSheet(tester, '2 due');
    await tester.tap(_log('Rent'));
    await tester.pump();
    await tester.tap(_log('Rent'), warnIfMissed: false);
    repository.gate.complete();
    await tester.pumpAndSettle();
    expect(repository.calls, 1);
  });

  testWidgets('a sheet closed mid-save still reports on Home', (tester) async {
    final repository = _Slow(_month([_rent, _phone]));
    await _pump(tester, repository);
    await _openSheet(tester, '2 due');
    await tester.tap(_log('Rent'));
    await tester.pump();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    repository.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text(r'Logged $1,450.00 · Rent'), findsOneWidget);
    expect(find.text('1 due'), findsOneWidget);
  });

  testWidgets('a long title and a big amount fit at 320dp and 200% text', (
    tester,
  ) async {
    final long = _repeat(
      'long',
      'Extraordinarily long apartment rent with parking, storage and utilities',
      9999999,
    );
    await _pump(
      tester,
      FixtureFinanceRepository(_month([long, _phone])),
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    await _openSheet(tester, '2 due');
    expect(tester.takeException(), isNull);
    expect(find.text(r'$99,999.99'), findsOneWidget);
    final button = find.byType(TextButton).last;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('at 200% text the amount and Log move under the title', (
    tester,
  ) async {
    await _pump(
      tester,
      FixtureFinanceRepository(
        _month([_repeat('flat', 'Apartment', 145000), _phone]),
      ),
      size: const Size(320, 640),
      textScale: 2,
    );
    await _openSheet(tester, '2 due');

    final title = tester.getRect(find.text('Apartment'));
    final amount = tester.getRect(find.text(r'$1,450.00').last);
    expect(amount.top, greaterThan(title.bottom));
    expect(amount.left, title.left);
  });

  testWidgets('at normal text the amount stays beside the title', (
    tester,
  ) async {
    await _pump(tester, FixtureFinanceRepository(_month([_rent, _phone])));
    await _openSheet(tester, '2 due');
    expect(
      tester.getRect(find.text(r'$45.00')).left,
      greaterThan(tester.getRect(find.text('Phone')).right),
    );
  });

  testWidgets('the card is one button to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, FixtureFinanceRepository(_month([_rent, _phone])));
    expect(
      tester.getSemantics(find.text('2 due')),
      isSemantics(
        label: '2 due\n\$1,495.00',
        isButton: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('reduced motion fades a row without moving it', (tester) async {
    await _pump(tester, FixtureFinanceRepository(_month([_rent, _phone])));
    await _openSheet(tester, '2 due');
    final size = find.ancestor(
      of: find.text('Housing · Due the 1st'),
      matching: find.byType(SizeTransition),
    );
    expect(size, findsNothing);
  });
}
