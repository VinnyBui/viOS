// Renders every screen of the app at 390x844 with fake data and writes a PNG
// of each, plus where its tappable parts sit, to build/screens/. Feeds the
// flow maps on the mockups canvas. Dev only; plain `flutter test` skips it.
//
//   flutter test dev/screens_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/month_switcher.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/split/data/split_group_providers.dart';
import 'package:vi_os/features/split/data/supabase_receipt_scanner.dart';
import 'package:vi_os/features/split/domain/receipt.dart';
import 'package:vi_os/features/split/domain/receipt_scanner.dart';
import 'package:vi_os/features/split/domain/split_group.dart';
import 'package:vi_os/features/split/presentation/split_tab_screen.dart';

import '../test/fake_auth_repository.dart';
import '../test/fake_fitness.dart';
import '../test/fake_split_group_repository.dart';
import 'finance_fixtures.dart';

final _out = Directory('build/screens');
final _boundary = GlobalKey();
final _rects = <String, Map<String, List<double>>>{};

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

Future<void> _pump(WidgetTester tester, List overrides) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...overrides],
      child: RepaintBoundary(key: _boundary, child: const ViosApp()),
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

Future<void> _back(WidgetTester tester) async {
  // System back, the way the owner leaves most screens.
  // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// The nearest thing above [f] that takes the tap (the button, not its
/// label), so a ring goes round what you'd actually press.
Finder _tappable(Finder f) {
  final up = find.ancestor(
    of: f,
    matching: find.byWidgetPredicate(
      (w) =>
          w is ButtonStyleButton ||
          w is IconButton ||
          w is InkWell ||
          w is ListTile ||
          w is TextField ||
          (w is GestureDetector && (w.onTap != null || w.onDoubleTap != null)),
    ),
  );
  return up.evaluate().isEmpty ? f : up.first;
}

/// Saves the screen as [name].png and the rects of [hot]: number → a finder,
/// or a list of finders ringed as one.
Future<void> _shot(
  WidgetTester tester,
  String name, [
  Map<int, Object> hot = const {},
]) async {
  await tester.pumpAndSettle();
  final rects = <String, List<double>>{};
  for (final MapEntry(:key, :value) in hot.entries) {
    Rect? r;
    for (final f in value is List ? value.cast<Finder>() : [value as Finder]) {
      if (f.evaluate().isEmpty) {
        // ignore: avoid_print
        print('MISSING $name #$key: $f');
        continue;
      }
      final one = tester.getRect(_tappable(f.last));
      r = r == null ? one : r.expandToInclude(one);
    }
    if (r != null) rects['$key'] = [r.left, r.top, r.width, r.height];
  }
  _rects[name] = rects;
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    _out.createSync(recursive: true);
    await File('${_out.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
}

class _Scanner implements ReceiptScanner {
  @override
  Future<Receipt> scan(Uint8List jpeg) async => const Receipt(
    merchant: 'Corner Bistro',
    items: [
      ReceiptItem(name: 'Cheeseburger', cents: 1695),
      ReceiptItem(name: 'Loaded fries', cents: 850),
      ReceiptItem(name: 'Caesar salad', cents: 1350),
      ReceiptItem(name: 'Lemonade', cents: 450),
    ],
    taxCents: 386,
    totalCents: 4731,
  );
}

const _people = [
  GroupPerson(id: 'me', name: '', isMe: true),
  GroupPerson(id: 'anna', name: 'Anna'),
  GroupPerson(id: 'ben', name: 'Ben'),
];

GroupBill _bill(String id, String paidBy, String place, int day, int each) =>
    GroupBill(
      id: id,
      paidBy: paidBy,
      place: place,
      date: DateTime(2026, 10, day),
      shares: {'me': each, 'anna': each, 'ben': each},
      draft: {
        'mode': 'even',
        'place': place,
        'bill': each * 3,
        'people': ['', 'Anna', 'Ben'],
        'personIds': ['me', 'anna', 'ben'],
      },
    );

List<SplitGroup> _groups() => [
  SplitGroup(
    id: 'trip',
    name: 'Weekend trip',
    people: _people,
    bills: [
      _bill('gas', 'me', 'Gas', 22, 1600),
      _bill('cabin', 'me', 'Cabin', 23, 9000),
      _bill('dinner', 'anna', 'Dinner', 23, 2400),
    ],
  ),
  SplitGroup(
    id: 'flat',
    name: 'Flatmates',
    people: _people,
    bills: [_bill('power', 'ben', 'Power bill', 20, 3100)],
  ),
];

/// Last month, for the past-month screens: the same plan and entries, dated
/// September.
final _september = FinanceMonth(
  month: DateTime(2026, 9),
  categories: demoMonth.categories,
  transactions: [
    for (final t in demoMonth.transactions)
      t.copyWith(date: DateTime(2026, 9, t.date.day)),
  ],
);

Future<void> _app(
  WidgetTester tester, {
  bool signedIn = true,
}) => _pump(tester, [
  authRepositoryProvider.overrideWithValue(
    FakeAuthRepository(signedIn: signedIn),
  ),
  financeRepositoryProvider.overrideWithValue(
    FixtureFinanceRepository(
      demoMonth,
      firstMonth: DateTime(2026, 7),
      others: {DateTime(2026, 9): _september},
    ),
  ),
  todayProvider.overrideWithValue(fixtureToday),
  splitGroupRepositoryProvider.overrideWithValue(
    FakeSplitGroupRepository(_groups()),
  ),
  receiptScannerProvider.overrideWithValue(_Scanner()),
  receiptPhotoProvider.overrideWithValue((_) async => Uint8List.fromList([1])),
  fitnessRepositoryProvider.overrideWithValue(
    FakeFitnessRepository(sampleLog()),
  ),
  fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
  fitnessUserIdProvider.overrideWithValue('test-user'),
  fitnessClockProvider.overrideWithValue(() => DateTime(2026, 11, 16, 18, 34)),
]);

void main() {
  setUpAll(() async {
    // The drifting light never ends, so nothing would ever settle.
    Motion.ambient = false;
    await _loadFonts();
  });
  tearDownAll(() {
    File('${_out.path}/rects.json')
        .writeAsStringSync(const JsonEncoder.withIndent(' ').convert(_rects));
  });

  testWidgets('login', (tester) async {
    await _app(tester, signedIn: false);
    await _shot(tester, 'login', {1: find.text('Sign in')});
  });

  testWidgets('finance', (tester) async {
    await _app(tester);
    await _shot(tester, 'home', {
      1: find.bySemanticsLabel('Finance, switch module'),
      2: find.byTooltip('Add transaction'),
      4: find.byTooltip('Budget'),
      5: find.byTooltip('Split'),
      6: find.byType(MonthPill),
    });

    await _tap(tester, find.byType(MonthPill));
    await _shot(tester, 'month_sheet', {1: find.text('September 2026')});
    await _tap(tester, find.text('September 2026'));
    await _shot(tester, 'home_past', {
      1: find.text('Back to October'),
      2: find.byTooltip('Add transaction'),
      3: find.byTooltip('Budget'),
    });
    await _tap(tester, find.byTooltip('Add transaction'));
    await _shot(tester, 'new_entry_past');
    await _back(tester);
    await _tap(tester, find.byTooltip('Budget'));
    await _shot(tester, 'budget_past', {1: find.text('Bills')});
    await _tap(tester, find.text('Bills'));
    await _tap(tester, find.text('Car Payment'));
    await _shot(tester, 'category_sheet_past');
    await _back(tester);
    await _back(tester);
    await _tap(tester, find.text('Back to October'));
    await _tap(tester, find.byTooltip('Home'));

    await _tap(tester, find.byTooltip('Add transaction'));
    await _shot(tester, 'new_entry');
    await _back(tester);

    await _tap(tester, find.bySemanticsLabel('Finance, switch module'));
    await _shot(tester, 'modules', {
      1: find.text('Fitness'),
      2: find.text('Sign out'),
    });
    await _back(tester);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await tester.pumpAndSettle();
    await _shot(tester, 'home_recent', {1: find.text('Noodle Bar')});
    await tester.tap(find.text('Noodle Bar'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Noodle Bar'));
    await tester.pumpAndSettle();
    await _shot(tester, 'entry');
    await _back(tester);

    await _tap(tester, find.byTooltip('Budget'));
    await _shot(tester, 'budget', {1: find.text('Bills')});
    await _tap(tester, find.text('Bills'));
    await _shot(tester, 'budget_group', {1: find.text('Car Payment')});
    await _tap(tester, find.text('Car Payment'));
    await _shot(tester, 'category_sheet');
  });

  testWidgets('split a bill', (tester) async {
    await _app(tester);
    await _tap(tester, find.byTooltip('Split'));
    await _shot(tester, 'split_tab', {
      1: [
        find.text('Scan receipt'),
        find.text('Choose a photo'),
        find.text('Type it in'),
      ],
      2: find.text('Weekend trip'),
      3: find.text('New group'),
    });

    await _tap(tester, find.text('Scan receipt'));
    await tester.enterText(find.byType(TextField).first, 'Anna');
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('One more person'));
    await tester.enterText(find.byType(TextField).last, 'Ben');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _shot(tester, 'split_people', {
      1: find.textContaining('Next: check'),
    });

    await _tap(tester, find.textContaining('Next: check'));
    await _shot(tester, 'split_items', {
      1: find.text('Next: who had what'),
      2: find.text('Split evenly'),
    });

    await _tap(tester, find.text('Next: who had what'));
    for (final (who, what) in [
      ('Me', 'Cheeseburger'),
      ('Me', 'Loaded fries'),
      ('Anna', 'Loaded fries'),
      ('Anna', 'Caesar salad'),
      ('Ben', 'Lemonade'),
      ('Ben', 'Loaded fries'),
    ]) {
      final f = find.bySemanticsLabel('$who, $what');
      if (f.evaluate().isNotEmpty) await _tap(tester, f);
    }
    await _shot(tester, 'split_assign', {1: find.text('See who owes what')});

    await _tap(tester, find.text('See who owes what'));
    await _shot(tester, 'split_result', {
      1: find.textContaining('to expenses'),
      2: find.text('Share totals'),
    });

    await _tap(tester, find.textContaining('to expenses'));
    await _shot(tester, 'split_new_entry');
    await _back(tester);
    await _back(tester);
    await _back(tester);

    await _tap(tester, find.text('Split evenly'));
    await _shot(tester, 'split_even', {1: find.text('Next: who owes what')});
    await _tap(tester, find.text('Next: who owes what'));
    await _shot(tester, 'split_even_result', {
      1: find.textContaining('to expenses'),
    });
  });

  testWidgets('split groups', (tester) async {
    await _app(tester);
    await _tap(tester, find.byTooltip('Split'));
    await _tap(tester, find.text('Weekend trip'));
    final bills = find.textContaining(RegExp(r'^\d+ bills?$'));
    await _shot(tester, 'group', {
      1: bills,
      2: find.text('Add a bill'),
      3: find.byTooltip('Group options'),
    });

    await _tap(tester, find.byTooltip('Group options'));
    await _shot(tester, 'group_menu', {1: find.text('Edit')});
    await _tap(tester, find.text('Edit'));
    await _shot(tester, 'group_edit');
    await _back(tester);

    await _tap(tester, bills);
    await _shot(tester, 'group_bills');
    await _back(tester);

    await _tap(tester, find.text('Add a bill'));
    await _shot(tester, 'group_add_bill');
    await _back(tester);
    await _back(tester);

    await _tap(tester, find.text('New group'));
    await _shot(tester, 'group_new');
  });

  testWidgets('fitness', (tester) async {
    await _app(tester);
    await _tap(tester, find.bySemanticsLabel('Finance, switch module'));
    await _tap(tester, find.text('Fitness'));
    await _shot(tester, 'activities', {
      1: find.byTooltip('Record'),
      2: find.text('Chest day').first,
      3: find.byTooltip('Progress'),
    });

    await _tap(tester, find.byTooltip('Progress'));
    await _shot(tester, 'progress');
    await _tap(tester, find.byTooltip('Activities'));

    await _tap(tester, find.text('Chest day').first);
    await _shot(tester, 'past_workout', {
      1: find.text('Incline press'),
      2: find.text('Repeat this workout'),
    });
    await _tap(tester, find.text('Incline press'));
    await _shot(tester, 'past_workout_open');
    await _back(tester);

    await _tap(tester, find.byTooltip('Record'));
    await _shot(tester, 'record', {1: find.byType(TextField)});
    await tester.enterText(find.byType(TextField), 'Chest day');
    await tester.pumpAndSettle();
    await _shot(tester, 'record_typed', {
      1: find.text('Repeat Chest day'),
      2: find.text('Start “Chest day” empty'),
    });

    await _tap(tester, find.text('Repeat Chest day'));
    await _tap(tester, find.text('Log set 1'));
    final bars = find.bySemanticsLabel(RegExp('Show the workout'));
    await _shot(tester, 'workout', {
      1: bars,
      2: find.byTooltip('Next exercise'),
      3: find.text('Finish'),
    });

    await _tap(tester, bars);
    await _shot(tester, 'workout_so_far');
    await _tap(tester, find.textContaining('Back to'));

    await _tap(tester, find.byTooltip('Next exercise'));
    await _shot(tester, 'workout_last', {1: find.byTooltip('Add exercise')});
    await _tap(tester, find.byTooltip('Add exercise'));
    await _shot(tester, 'exercise_picker');
    await _back(tester);

    await _tap(tester, find.text('Finish'));
    await _shot(tester, 'finish');
    await _back(tester);

    await _tap(tester, find.byTooltip('Leave workout'));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
    await _shot(tester, 'activities_resume', {
      1: find.text('Resume Chest day'),
    });
  });

  testWidgets('fitness, a new workout', (tester) async {
    await _app(tester);
    await _tap(tester, find.bySemanticsLabel('Finance, switch module'));
    await _tap(tester, find.text('Fitness'));
    await _tap(tester, find.byTooltip('Record'));
    await tester.enterText(find.byType(TextField), 'Back day');
    await tester.pumpAndSettle();
    await _shot(tester, 'record_new', {1: find.text('Start “Back day”')});
    await _tap(tester, find.text('Start “Back day”'));
    await _shot(tester, 'workout_empty', {1: find.text('Add exercise')});
  });
}
