import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/presentation/add_transaction_screen.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import '../../../dev/finance_fixtures.dart';

/// Home with the Add screen pushed over it, as in the app.
Future<FixtureFinanceRepository> _pump(
  WidgetTester tester, {
  FinanceMonth? month,
  Size size = const Size(390, 844),
  double textScale = 1,
  String? saveFailsWith,
  bool openAdd = true,
  FixtureFinanceRepository? fake,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final repository =
      fake ??
      FixtureFinanceRepository(
        month ?? freshMonth,
        saveFailsWith: saveFailsWith,
      );
  final router = GoRouter(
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
        ],
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeRepositoryProvider.overrideWithValue(repository),
        todayProvider.overrideWithValue(fixtureToday),
      ],
      child: MaterialApp.router(
        theme: AppTheme.night(),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (openAdd) await _openAdd(tester);
  return repository;
}

/// The first save lands, but the phone never hears back.
class _LostReply extends FixtureFinanceRepository {
  _LostReply() : super(freshMonth);

  final ids = <String>[];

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
    await super.addTransaction(
      id: id,
      categoryId: categoryId,
      amountCents: amountCents,
      date: date,
      note: note,
      location: location,
      everyMonth: everyMonth,
      items: items,
      splitBillId: splitBillId,
      savedAt: savedAt,
    );
    if (ids.length == 1) throw const FinanceFailure('No reply.');
  }
}

Future<void> _openAdd(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Add transaction'));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String keys) async {
  for (final k in keys.split('')) {
    final key = find.bySemanticsLabel(k == '.' ? 'Decimal point' : k);
    // At large text the keypad can sit below the fold.
    await tester.ensureVisible(key);
    await tester.tap(key);
    await tester.pump();
  }
}

/// The amount as a screen reader hears it; the digits render one by one.
String? _amount(WidgetTester tester) =>
    tester.getSemantics(find.bySemanticsLabel('Amount')).value;

Finder get _save => find.widgetWithText(FilledButton, 'Save');
Finder get _card => find.bySemanticsLabel(RegExp('^Category, '));

/// Opens the grid from the card and picks [name] in it.
Future<void> _pick(WidgetTester tester, String name) async {
  await tester.tap(_card);
  await tester.pumpAndSettle();
  final tile = find.text(name).last;
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<ButtonStyleButton>(button).onPressed != null;

void main() {
  testWidgets('a new entry is never filed under a removed category', (
    tester,
  ) async {
    const overtime = Category(
      id: 'ot',
      name: 'Overtime',
      group: BudgetGroup.income,
      budgetCents: 0,
      icon: CategoryIcon.pay,
    );
    final month = FinanceMonth(
      month: demoMonth.month,
      categories: [
        for (final c in demoMonth.categories)
          if (c.group != BudgetGroup.income) c,
      ],
      unplannedIncome: const [overtime],
      transactions: [
        Transaction(
          id: 'ot-pay',
          categoryId: overtime.id,
          amountCents: 15000,
          date: fixtureToday,
          createdAt: fixtureToday,
        ),
      ],
    );
    final repository = FixtureFinanceRepository(month);
    await _pump(tester, fake: repository, openAdd: false);
    await tester.ensureVisible(find.text(r'$150.00 of $0.00 in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(r'$150.00 of $0.00 in'));
    await tester.pumpAndSettle();
    await _openAdd(tester);

    expect(find.bySemanticsLabel(RegExp('^Category, Overtime')), findsNothing);
    await tester.tap(_card);
    await tester.pumpAndSettle();
    expect(find.text('Overtime'), findsNothing);
  });

  group('every month', () {
    Future<void> turnOn(WidgetTester tester) async {
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Every month'));
      await tester.tap(find.text('Every month'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Done'));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
    }

    testWidgets('counts on the chip and starts a repeat', (tester) async {
      final repository = await _pump(tester);
      await _type(tester, '12');
      await turnOn(tester);
      expect(find.bySemanticsLabel('Details, 1 added. Edit'), findsOneWidget);

      await tester.tap(_save);
      await tester.pumpAndSettle();

      expect(repository.repeats.single.amountCents, 1200);
    });

    testWidgets('is cleared by add another', (tester) async {
      final repository = await _pump(tester);
      await _type(tester, '12');
      await turnOn(tester);
      await tester.tap(find.text('Save and add another'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Add a location or note'), findsOneWidget);

      await _type(tester, '7');
      await tester.tap(_save);
      await tester.pumpAndSettle();

      expect(repository.repeats, hasLength(1));
      expect(repository.month.transactions, hasLength(2));
    });

    testWidgets('the sheet fits at 320dp and 200% text', (tester) async {
      await _pump(tester, size: const Size(320, 640), textScale: 2);
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Every month'), findsOneWidget);
    });
  });

  testWidgets('a retry reuses the id; the next entry gets a new one', (
    tester,
  ) async {
    final repository = _LostReply();
    await _pump(tester, fake: repository);
    await _type(tester, '12');
    await tester.tap(find.text('Save and add another'));
    await tester.pumpAndSettle();
    expect(find.text('No reply.'), findsOneWidget);

    await _type(tester, '5');
    await tester.tap(find.text('Save and add another'));
    await tester.pumpAndSettle();
    expect(repository.month.transactions.single.amountCents, 12500);

    await _type(tester, '7');
    await tester.tap(_save);
    await tester.pumpAndSettle();

    final [first, retry, next] = repository.ids;
    expect(retry, first);
    expect(next, isNot(first));
    expect(repository.month.transactions, hasLength(2));
  });

  testWidgets('save logs the entry and Home shows it', (tester) async {
    final repository = await _pump(tester);
    expect(find.text('New entry'), findsOneWidget);
    // Nothing logged yet and no filter: the first expense category.
    expect(find.text('Charging'), findsOneWidget);
    expect(_enabled(tester, _save), isFalse);

    await _pick(tester, 'Eat Out');
    await _type(tester, '18.4');
    expect(_amount(tester), r'$18.40');
    expect(find.text(r'$281.60 left after this'), findsOneWidget);

    // Location comes first in the sheet, then the note.
    await tester.tap(find.bySemanticsLabel('Add a location or note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Hayes St');
    await tester.enterText(find.byType(TextField).at(1), 'Noodle Bar');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Details, 2 added. Edit'), findsOneWidget);

    await tester.tap(_save);
    await tester.pumpAndSettle();

    final added = repository.month.transactions.single;
    expect(added.categoryId, 'eat');
    expect(added.amountCents, 1840);
    expect(added.date, fixtureToday);
    expect(added.note, 'Noodle Bar');
    expect(added.location, 'Hayes St');

    expect(find.text('New entry'), findsNothing);
    expect(find.textContaining(r'$751.60 left overall'), findsOneWidget);
    expect(find.text('Hayes St'), findsOneWidget);
    expect(find.text('Noodle Bar'), findsNothing);
  });

  testWidgets('starts on the category Home is filtered to', (tester) async {
    final repository = await _pump(tester, openAdd: false);

    await tester.ensureVisible(find.text('Shopping'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shopping'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing in Shopping this month yet.'), findsOneWidget);

    await _openAdd(tester);
    expect(find.text('Shopping'), findsOneWidget);
    await _type(tester, '5');
    await tester.tap(_save);
    await tester.pumpAndSettle();

    expect(repository.month.transactions.single.categoryId, 'shopping');
    expect(find.text(r'$5.00 spent this month'), findsOneWidget);
  });

  testWidgets('the next entry starts on the last category saved', (
    tester,
  ) async {
    await _pump(tester);
    await _pick(tester, 'Personal Care');
    await _type(tester, '12');
    await tester.tap(_save);
    await tester.pumpAndSettle();

    await _openAdd(tester);
    expect(find.text('Personal Care'), findsOneWidget);
  });

  testWidgets('save and add another keeps the category and day', (
    tester,
  ) async {
    final repository = await _pump(tester);

    await tester.tap(find.bySemanticsLabel(RegExp('^Date, ')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('23'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await _pick(tester, 'Car Insurance');

    await _type(tester, '262.27');
    await tester.tap(find.text('Save and add another'));
    await tester.pumpAndSettle();

    expect(find.text(r'Saved $262.27 · Car Insurance'), findsOneWidget);
    expect(find.text('Yesterday, Fri 23'), findsOneWidget);
    expect(find.text('Car Insurance'), findsOneWidget);
    expect(_enabled(tester, _save), isFalse);

    await _type(tester, '20');
    await tester.tap(_save);
    await tester.pumpAndSettle();

    expect(
      repository.month.transactions.map(
        (t) => (t.categoryId, t.amountCents, t.date.day),
      ),
      [('insurance', 26227, 23), ('insurance', 2000, 23)],
    );
  });

  testWidgets('close shuts the grid before it leaves', (tester) async {
    await _pump(tester);
    await tester.tap(_card);
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('New entry'), findsOneWidget);
    expect(find.text('Change'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('New entry'), findsNothing);
  });

  testWidgets('keys past two decimals are refused', (tester) async {
    await _pump(tester);
    await _type(tester, '1.234');
    await tester.pumpAndSettle();
    expect(_amount(tester), r'$1.23');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed save says so and keeps the entry', (tester) async {
    await _pump(tester, saveFailsWith: "Couldn't save it. Try again.");
    await _type(tester, '5');
    await tester.tap(_save);
    await tester.pumpAndSettle();

    expect(find.text("Couldn't save it. Try again."), findsOneWidget);
    expect(find.text('New entry'), findsOneWidget);
    expect(_amount(tester), r'$5.00');
    expect(_enabled(tester, _save), isTrue);
  });

  testWidgets('worst case fits at 320dp and 200% text', (tester) async {
    await _pump(
      tester,
      month: worstMonth,
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);

    await _type(tester, '99999.99');
    expect(_amount(tester), r'$99,999.99');
    await _pick(
      tester,
      'Groceries and household supplies for the whole apartment',
    );
    expect(tester.takeException(), isNull);
    expect(_enabled(tester, _save), isTrue);

    // A long location and note: the chip only shows a count, and the
    // sheet fits at 320dp and 200% text.
    await tester.tap(find.bySemanticsLabel('Add a location or note'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).at(0),
      'Phở Sài Gòn, 1234 Hayes Street, San Francisco' * 2,
    );
    await tester.enterText(
      find.byType(TextField).at(1),
      'Dinner with the whole team after the offsite' * 4,
    );
    expect(tester.takeException(), isNull);
    // The sheet scrolls down to Done, under "Every month", once the field
    // has finished bringing itself into view.
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The entry scrolls under the chips; Save is still reachable.
    await tester.ensureVisible(_save);
    await tester.pumpAndSettle();
    expect(_save.hitTestable(), findsOneWidget);
  });

  testWidgets('details sheet worst case: keyboard up, 320dp, 200% text, '
      'longest location and note', (tester) async {
    await _pump(tester, size: const Size(320, 640), textScale: 2);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);

    await tester.tap(find.bySemanticsLabel('Add a location or note'));
    await tester.pumpAndSettle();
    // The column limits: location 100, note 200.
    await tester.enterText(find.byType(TextField).at(0), 'Phở Sài Gòn ' * 20);
    await tester.enterText(
      find.byType(TextField).at(1),
      'Dinner with the whole team after the offsite ' * 8,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final location = tester.widget<TextField>(find.byType(TextField).at(0));
    final note = tester.widget<TextField>(find.byType(TextField).at(1));
    expect(location.controller!.text.characters.length, 100);
    expect(note.controller!.text.characters.length, 200);

    final done = find.widgetWithText(FilledButton, 'Done');
    await tester.ensureVisible(done);
    await tester.pumpAndSettle();
    expect(done.hitTestable(), findsOneWidget);
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Details, 2 added. Edit'), findsOneWidget);
  });

  testWidgets('details sheet counts code points, like the database', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.bySemanticsLabel('Add a location or note'));
    await tester.pumpAndSettle();
    // A family emoji is one character to the eye and five code points.
    await tester.enterText(find.byType(TextField).at(0), '👨‍👩‍👧' * 30);
    await tester.pumpAndSettle();
    final location = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(location.controller!.text.runes.length, lessThanOrEqualTo(100));
    expect(find.text('100/100'), findsOneWidget);
  });

  testWidgets('closing the details sheet without Done keeps the text', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.bySemanticsLabel('Add a location or note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'Noodle Bar');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(DetailsSheet), findsNothing);
    expect(find.bySemanticsLabel('Details, 1 added. Edit'), findsOneWidget);
  });

  group('card subtitle', () {
    final eat = freshMonth.category('eat')!;

    test('shows what is left after this entry', () {
      expect(cardSubtitle(freshMonth, eat, 1840), (
        r'$281.60 left after this',
        false,
      ));
      expect(cardSubtitle(freshMonth, eat, 0), (
        r'$300.00 left this month',
        false,
      ));
    });

    test('over budget is flagged', () {
      expect(cardSubtitle(freshMonth, eat, 31000), (
        r'$10.00 over after this',
        true,
      ));
    });

    test('income counts up', () {
      expect(cardSubtitle(freshMonth, freshMonth.category('pay')!, 100000), (
        r'$1,000.00 in after this',
        false,
      ));
    });

    test('an entry in another month leaves this month alone', () {
      expect(cardSubtitle(freshMonth, eat, 1840, sameMonth: false), (
        r'$300.00 left this month',
        false,
      ));
    });
  });

  test('day labels', () {
    final today = DateTime(2026, 10, 24);
    expect(dayLabel(today, today), 'Today, Sat 24');
    expect(dayLabel(DateTime(2026, 10, 23), today), 'Yesterday, Fri 23');
    expect(dayLabel(DateTime(2026, 10, 22), today), 'Thu 22 Oct');
    expect(dayLabel(DateTime(2025, 12, 31), today), 'Wed 31 Dec 2025');
    expect(
      dayLabel(DateTime(2026, 10, 31), DateTime(2026, 11, 1)),
      'Yesterday, Sat 31',
    );
  });

  group('typed dates', () {
    TextEditingValue type(String old, String next) =>
        DateDigitsFormatter().formatEditUpdate(
          TextEditingValue(
            text: old,
            selection: TextSelection.collapsed(offset: old.length),
          ),
          TextEditingValue(
            text: next,
            selection: TextSelection.collapsed(offset: next.length),
          ),
        );

    test('slashes go in as digits are typed', () {
      expect(type('', '01012001').text, '01/01/2001');
      expect(type('01', '010').text, '01/0');
      expect(type('01/01/2001', '01/01/20019').text, '01/01/2001');
      expect(type('', '1a2').text, '12');
    });

    test('deleting a slash takes the digit before it', () {
      final v = DateDigitsFormatter().formatEditUpdate(
        const TextEditingValue(
          text: '01/0',
          selection: TextSelection.collapsed(offset: 3),
        ),
        const TextEditingValue(
          text: '010',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      expect(v.text, '00');
      expect(v.selection.baseOffset, 1);
    });

    test('only whole, real dates parse', () {
      expect(parseTypedDate('01/31/2026'), DateTime(2026, 1, 31));
      expect(parseTypedDate('02/30/2026'), isNull);
      expect(parseTypedDate('13/01/2026'), isNull);
      expect(parseTypedDate('01/01/20'), isNull);
      expect(formatTypedDate(DateTime(2026, 3, 4)), '03/04/2026');
    });
  });

  testWidgets('a typed date gets its slashes and is saved', (tester) async {
    final repository = await _pump(tester);

    await tester.tap(find.bySemanticsLabel(RegExp('^Date, ')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Switch to input'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '10202026');
    await tester.pump();
    expect(find.text('10/20/2026'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Tue 20 Oct'), findsOneWidget);

    await _type(tester, '5');
    await tester.tap(_save);
    await tester.pumpAndSettle();
    expect(repository.month.transactions.single.date, DateTime(2026, 10, 20));
  });

  testWidgets('a typed date past the range says what to do', (tester) async {
    await _pump(tester);

    await tester.tap(find.bySemanticsLabel(RegExp('^Date, ')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Switch to input'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '01012001');
    await tester.tap(find.text('OK'));
    await tester.pump();
    expect(find.textContaining('Pick a day from'), findsOneWidget);
  });
}
