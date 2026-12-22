import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/split/data/split_group_providers.dart';
import 'package:vi_os/features/split/data/supabase_receipt_scanner.dart';
import 'package:vi_os/features/split/domain/receipt.dart';
import 'package:vi_os/features/split/domain/receipt_scanner.dart';
import 'package:vi_os/features/split/presentation/split_tab_screen.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';
import '../../fake_split_group_repository.dart';

/// Reads every photo as [receipt], or fails with [failure].
class _FakeScanner implements ReceiptScanner {
  _FakeScanner({this.receipt, this.failure});

  final Receipt? receipt;
  final String? failure;

  @override
  Future<Receipt> scan(Uint8List jpeg) async {
    if (failure case final f?) throw ScanFailure(f);
    return receipt!;
  }
}

/// Answers when [answer] completes.
class _SlowScanner implements ReceiptScanner {
  final answer = Completer<Receipt>();

  @override
  Future<Receipt> scan(Uint8List jpeg) => answer.future;
}

const _bistro = Receipt(
  merchant: 'Corner Bistro',
  items: [
    ReceiptItem(name: 'Cheeseburger', cents: 1695),
    ReceiptItem(name: 'Loaded fries', cents: 850),
  ],
  taxCents: 223,
  totalCents: 2768,
);

Future<FixtureFinanceRepository> _pump(
  WidgetTester tester, {
  ReceiptScanner? scanner,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repository = FixtureFinanceRepository(demoMonth);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true),
        ),
        financeRepositoryProvider.overrideWithValue(repository),
        todayProvider.overrideWithValue(fixtureToday),
        splitGroupRepositoryProvider.overrideWithValue(
          FakeSplitGroupRepository(),
        ),
        receiptScannerProvider.overrideWithValue(
          scanner ?? _FakeScanner(receipt: _bistro),
        ),
        receiptPhotoProvider.overrideWithValue(
          (_) async => Uint8List.fromList([1, 2, 3]),
        ),
      ],
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: const ViosApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Split'));
  await tester.pumpAndSettle();
  return repository;
}

/// Opens the Split tab's Add a bill sheet and taps the row labelled [row].
Future<void> _addBill(
  WidgetTester tester,
  String row, {
  bool settle = true,
}) async {
  await _tap(tester, find.byTooltip('Add a bill'));
  if (settle) {
    await _tap(tester, find.text(row));
  } else {
    await tester.tap(find.text(row));
  }
}

/// Taps the first match of [finder], scrolling the page down to it first
/// if it's below the fold (at large text most of the flow is).
Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          // The page's list; the footer scrolls too, but after it.
          .first,
    );
  }
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

/// Opens the tip choices and picks the one labelled [option].
Future<void> _pickTip(WidgetTester tester, String option) async {
  await _tap(tester, find.bySemanticsLabel(RegExp('^Tip, ')));
  await tester.tap(find.bySemanticsLabel(option));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the + opens a sheet with three ways to add a bill', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Scan receipt'), findsNothing);
    await _tap(tester, find.byTooltip('Add a bill'));
    expect(find.text('Add a bill'), findsOneWidget);
    for (final row in [
      'Scan receipt',
      'Choose a photo',
      'Type it in',
      'Use the camera',
      'From your gallery',
      'Add the items yourself',
    ]) {
      expect(find.text(row), findsOneWidget);
    }
  });

  testWidgets('scan, name people, assign, and log my share', (tester) async {
    final repository = await _pump(tester);
    expect(find.text('Split a bill'), findsOneWidget);

    await _addBill(tester, 'Scan receipt');
    expect(find.text("Who's splitting?"), findsOneWidget);
    expect(find.text('2 items read'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Anna');
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Next: check the 2 items'));
    expect(find.text('Corner Bistro'), findsOneWidget);
    expect(find.text('2 items read. Tap one to fix it.'), findsOneWidget);
    // No tip until one is picked: $25.45 and $2.23 tax.
    expect(find.bySemanticsLabel('Tip, None'), findsOneWidget);
    expect(find.text(r'$27.68'), findsOneWidget);
    // 18% of $25.45 is $4.58; with tax, $32.26.
    await _pickTip(tester, r'18%, $4.58');
    expect(find.text(r'$32.26'), findsOneWidget);
    expect(
      find.text(r"Matches the receipt's total of $27.68."),
      findsOneWidget,
    );

    await _tap(tester, find.text('Next: who had what'));
    // Nothing assigned yet: the button says what's missing.
    expect(find.text('2 items left · show the first'), findsOneWidget);
    await _tap(tester, find.bySemanticsLabel('Me, Cheeseburger'));
    await _tap(tester, find.bySemanticsLabel('Me, Loaded fries'));
    await _tap(tester, find.bySemanticsLabel('Anna, Loaded fries'));
    expect(find.text(r'$4.25 each'), findsOneWidget);

    await _tap(tester, find.text('See who owes what'));
    expect(
      find.text(r'Owed to you by 1 person. The bill was $32.26.'),
      findsOneWidget,
    );
    expect(find.text('Your share'), findsOneWidget);

    await _tap(tester, find.textContaining('to expenses'));
    expect(find.text('New entry'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));

    final added = repository.month.transactions.last;
    expect(added.location, 'Corner Bistro');
    expect(added.note, contains('split 2 ways'));
    expect(added.amountCents, greaterThan(2000));
    expect(
      [for (final i in added.items) (i.name, i.cents, i.myCents)],
      [('Cheeseburger', 1695, 1695), ('Loaded fries', 850, 425)],
    );
    expect(added.splitBillId, isNull);
    // Back Home, with the split behind it gone.
    expect(find.text('Left to spend'), findsOneWidget);
  });

  testWidgets('a discount on the whole bill, from the scan or typed', (
    tester,
  ) async {
    await _pump(
      tester,
      scanner: _FakeScanner(
        receipt: Receipt.fromJson({
          'merchant': 'Corner Bistro',
          'items': [
            {'name': 'Cheeseburger', 'price_cents': 2000},
            {'name': 'Loaded fries', 'price_cents': 1000},
          ],
          'bill_discount_cents': 300,
          'tax_cents': 200,
          'total_cents': 2900,
        }),
      ),
    );
    await _addBill(tester, 'Scan receipt');
    await _tap(tester, find.text('Next: check the 2 items'));
    expect(
      find.bySemanticsLabel(
        RegExp(r'^Discount, −\$3\.00, From the receipt\. Change$'),
      ),
      findsOneWidget,
    );
    expect(
      find.text(r"Matches the receipt's total of $29.00."),
      findsOneWidget,
    );

    // 10% of the $30.00 of items.
    await _tap(tester, find.bySemanticsLabel(RegExp('^Discount, ')));
    await tester.tap(find.text('% Percent'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '10');
    await tester.pumpAndSettle();
    expect(find.text(r'−$3.00'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp(r'^Discount, −\$3\.00, 10% off\. Change$')),
      findsOneWidget,
    );

    // More than the items is refused, with what to do.
    await _tap(tester, find.bySemanticsLabel(RegExp('^Discount, ')));
    await tester.tap(find.text(r'$ Amount'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '45');
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(
      find.text(r"That's more than the $30.00 of items. Enter up to $30.00."),
      findsOneWidget,
    );
    await tester.tap(find.text('Remove discount'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Discount, None. Change'), findsOneWidget);
    expect(find.text(r'$32.00'), findsOneWidget);
  });

  testWidgets('swipe an item away, then undo it', (tester) async {
    await _pump(
      tester,
      scanner: _FakeScanner(
        receipt: Receipt.fromJson({
          'merchant': 'Corner Bistro',
          'items': [
            {'name': 'Cheeseburger', 'price_cents': 1395},
            {'name': 'Loaded fries', 'price_cents': 850},
          ],
          'discount_cents': 300,
          'tax_cents': 223,
        }),
      ),
    );
    await _addBill(tester, 'Scan receipt');
    await _tap(tester, find.text('Next: check the 2 items'));
    expect(
      find.text(
        r'2 items read, with $3.00 in discounts taken off. Tap one to fix it.',
      ),
      findsOneWidget,
    );

    await tester.drag(find.text('Loaded fries'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Loaded fries'), findsNothing);
    expect(find.text(r'Removed Loaded fries · $8.50'), findsOneWidget);
    expect(
      find.text(
        '1 item read, with \$3.00 in discounts taken off. '
        'Tap one to fix it.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Loaded fries'), findsOneWidget);
  });

  testWidgets('while it reads: wait on people, watch it, or type instead', (
    tester,
  ) async {
    final scanner = _SlowScanner();
    await _pump(tester, scanner: scanner);
    await _addBill(tester, 'Scan receipt', settle: false);
    // The waiting bar and the reading line never settle, so pump by time.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Wait B: names go in while it reads.
    expect(find.text('Reading the receipt…'), findsWidgets);
    expect(
      find.text("Add who's here while it reads. Usually under 10 seconds."),
      findsOneWidget,
    );

    // Going ahead anyway shows Wait A.
    await tester.tap(
      find.bySemanticsLabel('Reading the receipt. Go ahead anyway'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Reading your receipt'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Reading the receipt… 3s'), findsOneWidget);

    // The items land on this screen when the read finishes.
    scanner.answer.complete(_bistro);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2 items read. Tap one to fix it.'), findsOneWidget);
    expect(find.text('Cheeseburger'), findsOneWidget);
  });

  testWidgets('type it in instead stops waiting for the scan', (tester) async {
    final scanner = _SlowScanner();
    await _pump(tester, scanner: scanner);
    await _addBill(tester, 'Scan receipt', settle: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(
      find.bySemanticsLabel('Reading the receipt. Go ahead anyway'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Type it in instead'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('What did you order?'), findsOneWidget);

    // A late answer is dropped, not dropped in.
    scanner.answer.complete(_bistro);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('What did you order?'), findsOneWidget);
    expect(find.textContaining('items read'), findsNothing);
  });

  testWidgets('a scan that fails falls back to typing it in', (tester) async {
    await _pump(
      tester,
      scanner: _FakeScanner(
        failure: "Scanning isn't set up yet. Type the items in instead.",
      ),
    );
    await _addBill(tester, 'Scan receipt');
    expect(find.text("Couldn't read the receipt"), findsOneWidget);
    // Nothing to check, so the next step is typing.
    await _tap(tester, find.text('Next: add the items'));

    expect(find.text('What did you order?'), findsOneWidget);
    expect(
      find.text("Scanning isn't set up yet. Type the items in instead."),
      findsOneWidget,
    );
    // A missing price says what to do.
    await tester.enterText(find.widgetWithText(TextField, 'Item'), 'Fries');
    await _tap(tester, find.widgetWithText(FilledButton, 'Add item'));
    expect(
      find.text(r'Enter a price like 12.50, up to $99,999.99.'),
      findsOneWidget,
    );
    await tester.enterText(find.widgetWithText(TextField, 'Price'), '8.50');
    await _tap(tester, find.widgetWithText(FilledButton, 'Add item'));
    expect(find.text('1 item. Tap one to change it.'), findsOneWidget);
    expect(find.text('Fries'), findsOneWidget);
  });

  testWidgets('the items go with the first entry only', (tester) async {
    final repository = await _pump(tester);
    await _addBill(tester, 'Scan receipt');
    await _tap(tester, find.text('Next: check the 2 items'));
    await _tap(tester, find.text('Split evenly'));
    await _tap(tester, find.text('Next: who owes what'));
    await _tap(tester, find.textContaining('to expenses'));
    await _tap(tester, find.text('Save and add another'));
    final first = repository.month.transactions.last;
    expect([for (final i in first.items) i.myCents], [null, null]);

    await tester.tap(find.bySemanticsLabel('7'));
    await tester.pump();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(repository.month.transactions.last.amountCents, 700);
    expect(repository.month.transactions.last.items, isEmpty);
  });

  testWidgets('evenly: the owner covers the odd cent', (tester) async {
    await _pump(tester);
    await _addBill(tester, 'Type it in');
    await _tap(tester, find.text('Next: add the items'));
    await _tap(tester, find.text('Split evenly'));
    expect(find.text('Enter the bill to see it.'), findsOneWidget);

    await _tap(tester, find.text('Bill, with tax'));
    await tester.enterText(find.byType(TextField), '99.40');
    await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
    // $99.40 and 18% is $117.29; four ways is $29.32, and a cent over.
    await _pickTip(tester, r'18%, $17.89');
    await _tap(tester, find.byTooltip('One more person'));
    await _tap(tester, find.byTooltip('One more person'));
    expect(find.text(r'$29.32'), findsWidgets);
    expect(
      find.text(
        r'You pay $29.33 to cover the odd cent. $87.96 is owed to you.',
      ),
      findsOneWidget,
    );

    // Who owes what: name someone by tapping them, then share or log mine.
    await _tap(tester, find.text('Next: who owes what'));
    expect(
      find.text(r'Owed to you by 3 people. The bill was $117.29.'),
      findsOneWidget,
    );
    expect(find.text('Tap to add a name'), findsNWidgets(3));
    await _tap(tester, find.bySemanticsLabel(RegExp(r'^Person 2, \$29\.32')));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Anna');
    await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
    expect(find.text('Anna'), findsWidgets);
    expect(find.text('Tap to add a name'), findsNWidgets(2));
    expect(find.text(r'Add my $29.33 to expenses'), findsOneWidget);
  });

  testWidgets('worst case fits at 320dp and 200% text', (tester) async {
    await _pump(
      tester,
      size: const Size(320, 640),
      textScale: 2,
      scanner: _FakeScanner(
        receipt: Receipt(
          merchant: 'The Extraordinarily Long Named Neighbourhood Brasserie',
          items: [
            for (var i = 0; i < 30; i++)
              ReceiptItem(
                name: 'Grilled salmon with seasonal vegetables number $i',
                cents: 99999 + i,
              ),
          ],
          taxCents: 123456,
          billDiscountCents: 1234567,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await _addBill(tester, 'Scan receipt');
    for (var i = 0; i < 10; i++) {
      await _tap(tester, find.byTooltip('One more person'));
    }
    expect(tester.takeException(), isNull);
    await _tap(tester, find.text('Next: check the 30 items'));
    expect(tester.takeException(), isNull);
    // The discount's line and its sheet, both ways, at their longest.
    await tester.scrollUntilVisible(
      find.text('Discount'),
      400,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 200,
    );
    await _tap(tester, find.text('Discount'));
    expect(tester.takeException(), isNull);
    await _tap(tester, find.text('% Percent'));
    await tester.enterText(find.byType(TextField), '100');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
    expect(
      find.bySemanticsLabel(RegExp(r'^Discount, −\$30,004\.05, 100% off')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await _tap(tester, find.text('Next: who had what'));
    expect(tester.takeException(), isNull);
    // 12 people: each item opens a sheet of names.
    await _tap(tester, find.text('Who had this?'));
    expect(tester.takeException(), isNull);
    await _tap(tester, find.bySemanticsLabel(RegExp('^Person 12, ')));
    await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
    expect(find.text('Who had this?'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
