// Worst-case renders of Every month on Budget bills at 320dp and 200% text,
// written to build/screens/worst_bill_*.png. Dev only.
//
//   flutter test dev/break_ui_bill_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/budget_plan.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/budget_screen.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import 'finance_fixtures.dart';

final _boundary = GlobalKey();

const _name = 'Apartment rent, parking and storage unit';
const _noSpaces = 'Internetandtelevisionsubscriptionbundle1';
const _max = 9999999;

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(
        File(f).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    await loader.load();
  }

  await family('Geist', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold'])
      'assets/fonts/Geist-$w.ttf',
  ]);
  await family('PlayfairDisplay', [
    for (final f in Directory('assets/fonts').listSync())
      if (f.path.contains('PlayfairDisplay') && f.path.endsWith('.ttf')) f.path,
  ]);
  final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent;
  final material = '${sdk.path}/artifacts/material_fonts';
  await family('MaterialIcons', ['$material/materialicons-regular.otf']);
  await family('Roboto', [
    for (final w in ['regular', 'medium', 'bold']) '$material/roboto-$w.ttf',
  ]);
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('build/screens').createSync(recursive: true);
    await File('build/screens/worst_bill_$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<void> _app(
  WidgetTester tester,
  FixtureFinanceRepository repository,
  Widget home, {
  double height = 640,
}) async {
  tester.view.physicalSize = Size(640, height * 2);
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeRepositoryProvider.overrideWithValue(repository),
        todayProvider.overrideWithValue(fixtureToday),
      ],
      child: RepaintBoundary(
        key: _boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.night(),
          home: home,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.last);
  await tester.pumpAndSettle();
  await tester.tap(finder.last);
  await tester.pumpAndSettle();
}

final _plan = BudgetPlan(
  month: DateTime(2026, 10),
  categories: [
    const PlanCategory(
      id: 'pay',
      group: BudgetGroup.income,
      name: 'Paychecks',
      icon: CategoryIcon.pay,
      amountCents: _max,
    ),
    const PlanCategory(
      id: 'rent',
      group: BudgetGroup.bills,
      name: _name,
      icon: CategoryIcon.bill,
      amountCents: _max,
    ),
  ],
);

/// The keyboard is 280dp tall.
Future<void> _sheet(
  WidgetTester tester, {
  required bool edit,
  required double height,
}) async {
  final prefix = '${edit ? 'edit' : 'add'}_${height.round()}';
  await _app(
    tester,
    FixtureFinanceRepository(emptyMonth, plan: _plan),
    const BudgetScreen(),
    height: height,
  );
  await _tap(tester, find.text('Bills'));
  await _tap(tester, find.text(edit ? _name : 'Add to Bills'));
  if (!edit) {
    await tester.enterText(find.widgetWithText(TextField, 'Name'), _noSpaces);
    await tester.enterText(find.byKey(const ValueKey('amount')), '99999.99');
    await tester.showKeyboard(find.widgetWithText(TextField, 'Name'));
  }
  await _shot(tester, '${prefix}_off');
  tester.view.viewInsets = const FakeViewPadding(bottom: 560);
  await tester.pumpAndSettle();
  await _shot(tester, '${prefix}_off_keyboard');

  await tester.ensureVisible(find.text('Every month'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Every month'));
  await tester.pumpAndSettle();
  final field = find.widgetWithText(TextField, 'Due day');
  expect(tester.getRect(field).bottom, lessThanOrEqualTo(height - 280));
  await _shot(tester, '${prefix}_on_keyboard');

  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
  await _shot(tester, '${prefix}_error_keyboard');
  tester.view.resetViewInsets();
  await tester.ensureVisible(find.text(edit ? 'Save' : 'Add'));
  await _shot(tester, '${prefix}_error_end');
  await tester.pump(const Duration(seconds: 1));
}

Category _bill(String id, String name, BudgetGroup group) => Category(
  id: id,
  name: name,
  group: group,
  budgetCents: _max,
  icon: CategoryIcon.bill,
  dueDay: 28,
);

final _month = FinanceMonth(
  month: DateTime(2026, 10),
  categories: [
    _bill('a', _name, BudgetGroup.bills),
    _bill('b', _noSpaces, BudgetGroup.bills),
    _bill('c', 'Car Loan', BudgetGroup.debt),
    _bill('d', 'Water', BudgetGroup.bills),
    const Category(
      id: 'eat',
      name: 'Eat Out',
      group: BudgetGroup.expenses,
      budgetCents: 30000,
      icon: CategoryIcon.food,
    ),
  ],
  transactions: const [],
  repeating: [
    for (final (id, title) in [('r1', _name), ('r2', 'Parking')])
      RepeatingEntry(
        id: id,
        categoryId: 'eat',
        amountCents: _max,
        note: title,
        dayOfMonth: 28,
        startsMonth: DateTime(2026, 8),
      ),
  ],
);

void main() {
  setUpAll(() async {
    Motion.ambient = false;
    await _loadFonts();
  });

  for (final edit in [false, true]) {
    for (final height in [640.0, 568.0]) {
      testWidgets('category sheet, edit $edit, $height', (tester) async {
        await _sheet(tester, edit: edit, height: height);
      });
    }
  }

  testWidgets('card and due sheet', (tester) async {
    await _app(
      tester,
      FixtureFinanceRepository(_month),
      const FinanceHomeScreen(),
    );
    final card = find.text('6 due');
    await tester.ensureVisible(card);
    await _shot(tester, 'card');
    await _tap(tester, card);
    await _shot(tester, 'due_sheet');
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -600),
    );
    await _shot(tester, 'due_sheet_middle');
    await _tap(tester, find.text('Log'));
    await _shot(tester, 'due_sheet_logged');
  });
}
