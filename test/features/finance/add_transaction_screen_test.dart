import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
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
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final repository = FixtureFinanceRepository(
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

    await tester.tap(find.bySemanticsLabel('Add a note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Pho Saigon');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.text('Pho Saigon'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Add a location'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hayes St');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.text('Hayes St'), findsOneWidget);

    await tester.tap(_save);
    await tester.pumpAndSettle();

    final added = repository.month.transactions.single;
    expect(added.categoryId, 'eat');
    expect(added.amountCents, 1840);
    expect(added.date, fixtureToday);
    expect(added.note, 'Pho Saigon');
    expect(added.location, 'Hayes St');

    // Back on Home, refreshed.
    expect(find.text('New entry'), findsNothing);
    expect(find.text(r'$751.60'), findsOneWidget);
    expect(find.text('Hayes St'), findsOneWidget);
    expect(find.text('Pho Saigon'), findsNothing);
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
    // Home is still filtered, now with the new entry.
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
    // The calendar opens on today; pick the 23rd.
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

    // A long note and location wrap the chips onto more rows.
    for (final (chip, text) in [
      ('Add a note', 'Dinner with the whole team after the offsite' * 4),
      ('Add a location', 'Phở Sài Gòn, 1234 Hayes Street, San Francisco' * 2),
    ]) {
      await tester.tap(find.bySemanticsLabel(chip));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    // The entry scrolls under the taller chips; Save is still reachable.
    await tester.ensureVisible(_save);
    await tester.pumpAndSettle();
    expect(_save.hitTestable(), findsOneWidget);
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
