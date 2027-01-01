import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/budget_plan.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/budget_screen.dart';
import 'package:vi_os/features/finance/presentation/category_style.dart';
import 'package:vi_os/features/finance/presentation/month_switcher.dart';

import '../../../dev/finance_fixtures.dart';

PlanCategory _c(
  String id,
  BudgetGroup group,
  String name,
  int cents, {
  int? due,
}) => PlanCategory(
  id: id,
  group: group,
  name: name,
  icon: CategoryIcon.misc,
  amountCents: cents,
  dueDay: due,
);

/// The owner's sheet: $2,000 in, $1,995.26 planned.
final _sheet = BudgetPlan(
  month: DateTime(2026, 10),
  categories: [
    _c('pay', BudgetGroup.income, 'Paychecks', 200000),
    _c('ot', BudgetGroup.income, 'OT', 0),
    _c('roth', BudgetGroup.savings, 'Roth IRA', 20000),
    _c('claude', BudgetGroup.bills, 'Claude', 2000, due: 1),
    _c('apple', BudgetGroup.bills, 'Apple', 299, due: 4),
    _c('ins', BudgetGroup.bills, 'Car Insurance', 26227, due: 11),
    _c('car', BudgetGroup.bills, 'Car Payment', 50000, due: 11),
    _c('charging', BudgetGroup.expenses, 'Charging', 12000),
    _c('eat', BudgetGroup.expenses, 'Eat Out', 30000),
    _c('care', BudgetGroup.expenses, 'Personal Care', 15000),
    _c('shop', BudgetGroup.expenses, 'Shopping', 15000),
    _c('misc', BudgetGroup.expenses, 'Misc', 5000),
    _c('discover', BudgetGroup.debt, 'Discover Loan', 18000, due: 6),
    _c('student', BudgetGroup.debt, 'Student Loan', 6000, due: 17),
  ],
);

Future<void> _everyMonth(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Every month'));
  await tester.tap(find.text('Every month'));
  await tester.pumpAndSettle();
}

Future<void> _pickMonth(WidgetTester tester, String name) async {
  await tester.tap(find.byType(MonthPill));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

Future<FixtureFinanceRepository> _pump(
  WidgetTester tester,
  BudgetPlan plan, {
  Size size = const Size(390, 844),
  double textScale = 1,
  String? failWith,
  DateTime? today,
  DateTime? firstMonth,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final repository = FixtureFinanceRepository(
    emptyMonth,
    plan: plan,
    failWith: failWith,
    firstMonth: firstMonth,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeRepositoryProvider.overrideWithValue(repository),
        todayProvider.overrideWithValue(today ?? fixtureToday),
      ],
      child: MaterialApp(
        theme: AppTheme.night(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        // A screen underneath, so leaving the budget has somewhere to go.
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const BudgetScreen()),
                ),
                child: const Text('Open budget'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open budget'));
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _tapRow(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.text(name).last);
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

/// The icon row reads 'Icon, Food'; the choices under it read 'Food'.
Finder get _iconField => find.bySemanticsLabel(RegExp(r'^Icon, '));

String _iconShown(WidgetTester tester) => tester.getSemantics(_iconField).label;

Future<void> _pickIcon(WidgetTester tester, String name) async {
  final choice = find.bySemanticsLabel(name);
  if (choice.evaluate().isEmpty) {
    await tester.ensureVisible(_iconField);
    await tester.tap(_iconField);
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(choice);
  await tester.pumpAndSettle();
  await tester.tap(choice);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('overview: left to assign and each group', (tester) async {
    await _pump(tester, _sheet);

    expect(find.text('Oct 2026'), findsOneWidget);
    expect(find.text('Left to assign'), findsOneWidget);
    expect(find.text(r'$4.74'), findsOneWidget);
    expect(find.text(r'of $2,000.00'), findsOneWidget);
    expect(find.text('Coming in'), findsOneWidget);
    expect(find.text(r'$785.26'), findsOneWidget);
    // Bills and Expenses both round to 39%.
    expect(find.text('39% of income'), findsNWidgets(2));
    expect(find.byType(FilledButton), findsNothing);
    expect(find.textContaining('Save'), findsNothing);
  });

  testWidgets('change an amount in a group, then save it', (tester) async {
    final repo = await _pump(tester, _sheet);

    await _tapRow(tester, 'Bills');
    // The donut's middle is just the group's total.
    // TalkBack hears the total after the slices, on the donut itself.
    expect(
      find.bySemanticsLabel(
        RegExp(r'^Bills by category: .*\. Total, \$785\.26$'),
      ),
      findsOneWidget,
    );
    expect(find.text('4 categories'), findsNothing);
    expect(find.text('Due the 11th'), findsNWidgets(2));
    expect(find.text('Tap a category to change it.'), findsNothing);

    await _tapRow(tester, 'Car Payment');
    await tester.enterText(find.byKey(const ValueKey('amount')), '450');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text(r'$450.00'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.text(r'$54.74'), findsOneWidget);

    await tester.tap(find.text('Save 1 change'));
    await tester.pumpAndSettle();

    final edit = repo.savedEdits!.single;
    expect(edit.category.id, 'car');
    expect(edit.category.amountCents, 45000);
    expect(edit.budgetChanged, isTrue);
    // Budget is a tab, so it stays, says so and has nothing left to save.
    expect(find.text('Budget saved.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('Save 1 change'), findsNothing);
  });

  testWidgets('add a category to a group', (tester) async {
    final repo = await _pump(tester, _sheet);

    await _tapRow(tester, 'Debt');
    await tester.tap(find.text('Add to Debt'));
    await tester.pumpAndSettle();
    expect(find.text('New in Debt'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Give it a name.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Car Loan');
    await tester.enterText(find.byKey(const ValueKey('amount')), '1.2.3');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter an amount like'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('amount')), '99');
    await _everyMonth(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Due day'), '32');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pick a day from 1 to 31'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Due day'), '3');
    // Only expenses pick an icon; debt keeps its own.
    expect(_iconField, findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Car Loan'), findsOneWidget);
    expect(find.text('Due the 3rd'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save 1 change'));
    await tester.pumpAndSettle();
    final edit = repo.savedEdits!.single;
    expect(edit.category.id, isNull);
    expect(edit.category.amountCents, 9900);
    expect(edit.category.dueDay, 3);
    expect(edit.category.icon, CategoryIcon.loan);
    expect(edit.sortOrder, 3);
  });

  testWidgets('changing only the icon saves it as a detail', (tester) async {
    final repo = await _pump(tester, _sheet);

    await _tapRow(tester, 'Expenses');
    await _tapRow(tester, 'Eat Out');
    expect(_iconShown(tester), 'Icon, Other');
    await _pickIcon(tester, 'Food');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save 1 change'));
    await tester.pumpAndSettle();
    final edit = repo.savedEdits!.single;
    expect(edit.category.id, 'eat');
    expect(edit.category.icon, CategoryIcon.food);
    expect(edit.detailsChanged, isTrue);
    expect(edit.budgetChanged, isFalse);
  });

  testWidgets(
    'icon row opens to ten choices; the chosen one again goes back to Other',
    (tester) async {
      await _pump(tester, _sheet);

      await _tapRow(tester, 'Expenses');
      await _tapRow(tester, 'Personal Care');
      expect(find.bySemanticsLabel('Food'), findsNothing);
      await _pickIcon(tester, 'Food');
      for (final icon in CategoryIcon.everyday) {
        expect(find.bySemanticsLabel(categoryIconLabel(icon)), findsOneWidget);
      }
      expect(find.bySemanticsLabel('Bill'), findsNothing);
      expect(_iconShown(tester), 'Icon, Food');
      await _pickIcon(tester, 'Food');
      expect(_iconShown(tester), 'Icon, Other');
      // The sheet stays open; let its timers finish.
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets('remove a category', (tester) async {
    final repo = await _pump(tester, _sheet);

    await _tapRow(tester, 'Expenses');
    await _tapRow(tester, 'Misc');
    expect(find.textContaining('Its past entries stay.'), findsNothing);
    // Entering a field carries on from the end of what's there.
    final name = find.widgetWithText(TextField, 'Name');
    await tester.tapAt(tester.getTopLeft(name) + const Offset(80, 20));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(name);
    expect(field.controller!.selection.baseOffset, 'Misc'.length);
    await tester.tap(find.text('Remove from budget'));
    await tester.pumpAndSettle();
    expect(find.text('Misc'), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save 1 change'));
    await tester.pumpAndSettle();
    expect(repo.savedEdits!.single.category.removed, isTrue);
  });

  testWidgets('a name already in the group is refused, whatever its case', (
    tester,
  ) async {
    await _pump(tester, _sheet);

    await _tapRow(tester, 'Bills');
    await _tapRow(tester, 'Add to Bills');
    await tester.enterText(find.widgetWithText(TextField, 'Name'), ' APPLE ');
    await tester.enterText(find.byKey(const ValueKey('amount')), '3');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(
      find.text('You already have Apple. Pick another name.'),
      findsOneWidget,
    );
    // The sheet stays open; let its timers finish.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('adding back one removed in this edit restores it', (
    tester,
  ) async {
    final repo = await _pump(tester, _sheet);

    await _tapRow(tester, 'Bills');
    await _tapRow(tester, 'Apple');
    await tester.tap(find.text('Remove from budget'));
    await tester.pumpAndSettle();
    expect(find.text('Apple'), findsNothing);

    await _tapRow(tester, 'Add to Bills');
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'aPpLe');
    await tester.enterText(find.byKey(const ValueKey('amount')), '3.99');
    await _everyMonth(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Due day'), '4');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Apple'), findsOneWidget);
    expect(find.text('aPpLe'), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save 1 change'));
    await tester.pumpAndSettle();
    final edit = repo.savedEdits!.single;
    expect(edit.category.id, 'apple');
    expect(edit.category.name, 'Apple');
    expect(edit.category.removed, isFalse);
    expect(edit.category.amountCents, 399);
  });

  test('names match whatever their case', () {
    expect(sameName('ApPlE', 'Apple'), isTrue);
    expect(sameName(' apple ', 'APPLE'), isTrue);
    expect(sameName('Apple Music', 'Apple'), isFalse);
  });

  testWidgets('leaving with unsaved changes asks first', (tester) async {
    await _pump(
      tester,
      _sheet,
      today: DateTime(2027, 1, 10),
      firstMonth: DateTime(2026, 10),
    );

    await _tapRow(tester, 'Savings');
    await _tapRow(tester, 'Roth IRA');
    await tester.enterText(find.byKey(const ValueKey('amount')), '300');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Back to budget'));
    await tester.pumpAndSettle();
    expect(find.text('Save 1 change'), findsOneWidget);

    // The overview is a tab with no back button; system back asks.
    expect(find.byTooltip('Back'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard 1 change?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Save 1 change'), findsOneWidget);

    await _pickMonth(tester, 'December 2026');
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Dec 2026'), findsOneWidget);
    expect(find.text('Save 1 change'), findsNothing);
  });

  testWidgets('a save that fails says so and keeps the edits', (tester) async {
    final repo = await _pump(tester, _sheet);
    repo.saveFailsWith = 'No connection. Check your internet and try again.';

    await _tapRow(tester, 'Savings');
    await _tapRow(tester, 'Roth IRA');
    await tester.enterText(find.byKey(const ValueKey('amount')), '300');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save 1 change'));
    await tester.pumpAndSettle();

    expect(
      find.text('No connection. Check your internet and try again.'),
      findsOneWidget,
    );
    expect(find.text('Save 1 change'), findsOneWidget);
  });

  testWidgets('a retry sends a new category under the same id, edited or not', (
    tester,
  ) async {
    final repo = await _pump(tester, _sheet);
    final name = find.widgetWithText(TextField, 'Name');
    Future<void> saveSheet(String button) async {
      await tester.tap(find.widgetWithText(FilledButton, button));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save 1 change'));
      await tester.pumpAndSettle();
    }

    repo.saveFailsWith = "Supabase didn't respond. Try again.";
    await _tapRow(tester, 'Expenses');
    await _tapRow(tester, 'Add to Expenses');
    await tester.enterText(name, 'Pet');
    await saveSheet('Add');

    repo.saveFailsWith = null;
    await _tapRow(tester, 'Expenses');
    await _tapRow(tester, 'Pet');
    await tester.enterText(name, 'Vet');
    await saveSheet('Save');

    final [first, retry] = [
      for (final edits in repo.triedEdits) edits.single.category,
    ];
    expect((first.id, retry.id), (null, null));
    expect((first.name, retry.name), ('Pet', 'Vet'));
    expect(first.newId, isNotNull);
    expect(retry.newId, first.newId);
  });

  testWidgets('first run: nothing planned yet', (tester) async {
    await _pump(tester, BudgetPlan(month: DateTime(2026, 10), categories: []));

    expect(find.text('Add income to start'), findsOneWidget);
    expect(find.text(r'$0.00'), findsWidgets);
    expect(find.text('Nothing yet'), findsNWidgets(5));

    await _tapRow(tester, 'Income');
    expect(find.text('Nothing in Income yet.'), findsOneWidget);
  });

  testWidgets('hint shows with no out-group categories and can be closed', (
    tester,
  ) async {
    await _pump(
      tester,
      BudgetPlan(
        month: DateTime(2026, 10),
        categories: [_c('pay', BudgetGroup.income, 'Paychecks', 200000)],
      ),
      size: const Size(320, 700),
      textScale: 2,
    );
    const hint = 'Tap a group to add what you pay or spend on.';
    expect(find.text(hint), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Hide hint'));
    await tester.pumpAndSettle();
    expect(find.text(hint), findsNothing);
  });

  testWidgets('hint stays hidden once a category exists', (tester) async {
    await _pump(tester, _sheet);
    expect(
      find.text('Tap a group to add what you pay or spend on.'),
      findsNothing,
    );
  });

  testWidgets('the month sheet goes back to the first month, never ahead', (
    tester,
  ) async {
    await _pump(
      tester,
      _sheet,
      today: DateTime(2027, 1, 10),
      firstMonth: DateTime(2026, 8),
    );
    expect(find.text('Jan 2027'), findsOneWidget);
    expect(find.text('Past month'), findsNothing);

    await tester.tap(find.text('Jan 2027'));
    await tester.pumpAndSettle();
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('February 2027'), findsNothing);
    // Three showing; the rest are a scroll away.
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('October 2026').hitTestable(), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('August 2026'));
    await tester.pumpAndSettle();

    expect(find.text('Aug 2026'), findsOneWidget);
    expect(find.text('Past month'), findsOneWidget);
    await tester.tap(find.text('Back to January'));
    await tester.pumpAndSettle();
    expect(find.text('Jan 2027'), findsOneWidget);
  });

  testWidgets("a past month's category sheet says it changes that month", (
    tester,
  ) async {
    await _pump(tester, _sheet, firstMonth: DateTime(2026, 8));
    await _pickMonth(tester, 'September 2026');
    await _tapRow(tester, 'Savings');
    await _tapRow(tester, 'Roth IRA');
    expect(find.text('September only'), findsOneWidget);
    // The name isn't per month, so the sheet says so.
    expect(find.text('The name changes in every month.'), findsOneWidget);
  });

  testWidgets('a month change is announced to screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _sheet, firstMonth: DateTime(2026, 8));
    await _pickMonth(tester, 'September 2026');
    expect(
      tester.getSemantics(
        find.bySemanticsLabel('Viewing September 2026. Change month'),
      ),
      isSemantics(isLiveRegion: true),
    );
    semantics.dispose();
  });

  testWidgets('load error offers a retry', (tester) async {
    await _pump(
      tester,
      _sheet,
      failWith: "Couldn't load the budget. Try again.",
    );
    expect(find.text("Couldn't load the budget. Try again."), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('worst case fits at 320dp and 200% text', (tester) async {
    await _pump(tester, worstPlan, size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('Over-planned'), findsOneWidget);
    // On one line, shrunk to fit rather than broken mid-word.
    final title = tester.renderObject<RenderParagraph>(
      find.text('Over-planned'),
    );
    expect(
      title.size.height,
      lessThan(title.getMaxIntrinsicHeight(double.infinity) * 1.5),
    );
    expect(find.text(r'$99,999.99'), findsOneWidget);

    await _tapRow(tester, 'Bills');
    expect(tester.takeException(), isNull);
    expect(
      find.text('Kaiser dental and vision premium, family'),
      findsOneWidget,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // The edit sheet's buttons keep their whole labels.
    await _tapRow(tester, 'Apple');
    expect(tester.takeException(), isNull);
    expect(
      find.widgetWithText(OutlinedButton, 'Remove from budget'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Done'), findsOneWidget);
  });

  testWidgets('icon grid fits five to a row at 320dp and 200% text', (
    tester,
  ) async {
    await _pump(tester, worstPlan, size: const Size(320, 640), textScale: 2);
    await _tapRow(tester, 'Expenses');
    await _tapRow(tester, 'Personal Care');
    await _pickIcon(tester, 'Fun');
    expect(tester.takeException(), isNull);
    expect(_iconShown(tester), 'Icon, Fun');
    expect(
      tester.getSize(find.bySemanticsLabel('Food')).width,
      greaterThanOrEqualTo(48),
    );
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('edit sheet worst case: longest name, largest amount', (
    tester,
  ) async {
    await _pump(tester, worstPlan, size: const Size(320, 640), textScale: 2);
    await _tapRow(tester, 'Bills');
    await _tapRow(tester, 'Kaiser dental and vision premium, family');
    expect(tester.takeException(), isNull);

    final amount = find.byKey(const ValueKey('amount'));
    // Screen readers name the amount, and the pencil goes while it's edited.
    expect(find.bySemanticsLabel(RegExp('Monthly amount')), findsOneWidget);
    expect(find.byTooltip('Edit amount'), findsOneWidget);
    await tester.enterText(amount, '99999.99');
    await tester.pump();
    expect(find.byTooltip('Edit amount'), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('99,999.99'), findsOneWidget);
    // The whole amount shows: the type shrinks instead of scrolling it.
    final editable = tester
        .state<EditableTextState>(
          find.descendant(of: amount, matching: find.byType(EditableText)),
        )
        .renderEditable;
    expect(
      editable.getMaxIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(editable.size.width + 1),
    );

    // Errors at large text keep the buttons reachable.
    await tester.enterText(find.widgetWithText(TextField, 'Due day'), '32');
    await tester.enterText(find.widgetWithText(TextField, 'Name'), '');
    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Give it a name.'), findsOneWidget);
  });

  Finder dueField() => find.widgetWithText(TextField, 'Due day');

  testWidgets('a new bill starts off; on needs a day, off drops it', (
    tester,
  ) async {
    final repo = await _pump(tester, _sheet);
    await _tapRow(tester, 'Bills');
    await _tapRow(tester, 'Add to Bills');
    expect(dueField(), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Phone');
    await tester.enterText(find.byKey(const ValueKey('amount')), '45');

    await _everyMonth(tester);
    expect(tester.widget<TextField>(dueField()).focusNode!.hasFocus, isTrue);
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Pick a day from 1 to 31.'), findsOneWidget);

    await tester.enterText(dueField(), '8');
    await _everyMonth(tester);
    expect(dueField(), findsNothing);
    expect(find.text('Pick a day from 1 to 31.'), findsNothing);
    await _everyMonth(tester);
    expect(find.text('8'), findsOneWidget);
    await _everyMonth(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save 1 change'));
    await tester.pumpAndSettle();
    expect(repo.savedEdits!.single.category.dueDay, isNull);
  });

  testWidgets('a bill with a day starts on, and turning it off saves none', (
    tester,
  ) async {
    final repo = await _pump(tester, _sheet);
    await _tapRow(tester, 'Bills');
    await _tapRow(tester, 'Apple');
    expect(dueField(), findsOneWidget);

    await _everyMonth(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save 1 change'));
    await tester.pumpAndSettle();

    final edit = repo.savedEdits!.single;
    expect(edit.category.id, 'apple');
    expect(edit.category.dueDay, isNull);
    expect(edit.budgetChanged, isTrue);
  });

  testWidgets('Next on the name goes to the due day while on', (tester) async {
    await _pump(tester, _sheet);
    await _tapRow(tester, 'Bills');
    await _tapRow(tester, 'Apple');
    await tester.showKeyboard(find.widgetWithText(TextField, 'Name'));
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(dueField()).focusNode!.hasFocus, isTrue);
    // Lets the cursor's tap window run out.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a past month has a plain due day, which can be left empty', (
    tester,
  ) async {
    final repo = await _pump(tester, _sheet, firstMonth: DateTime(2026, 8));
    await _pickMonth(tester, 'September 2026');
    await _tapRow(tester, 'Bills');
    await _tapRow(tester, 'Apple');
    expect(find.text('Every month'), findsNothing);
    final day = find.widgetWithText(TextField, 'Due day');
    expect(tester.widget<TextField>(day).controller!.text, '4');

    await tester.enterText(day, '32');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('Pick a day from 1 to 31, or leave it empty.'),
      findsOneWidget,
    );

    await tester.enterText(day, '');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save 1 change'));
    await tester.pumpAndSettle();
    expect(repo.savedEdits!.single.category.dueDay, isNull);
  });

  testWidgets('only bills and debt have Every month', (tester) async {
    await _pump(tester, _sheet);
    await _tapRow(tester, 'Savings');
    await _tapRow(tester, 'Roth IRA');
    expect(find.text('Every month'), findsNothing);
    expect(dueField(), findsNothing);
  });

  test('shares and ordinals', () {
    expect(shareOfIncome(78526, 200000), '39% of income');
    expect(shareOfIncome(474, 200000), '<1% of income');
    expect(shareOfIncome(0, 200000), '0% of income');
    expect(shareOfIncome(5, 0), 'No income planned');
    expect(
      [1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 31].map(ordinal).join(' '),
      '1st 2nd 3rd 4th 11th 12th 13th 21st 22nd 23rd 31st',
    );
  });
}
