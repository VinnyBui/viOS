// Renders every screen of the app at 390x844 with fake data and writes a PNG
// of each, plus where its tappable parts sit, to build/screens/. Feeds the
// flow maps on the mockups canvas. Dev only; plain `flutter test` skips it.
//
//   flutter test dev/screens_test.dart
import 'dart:async';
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
import 'package:vi_os/features/auth/domain/auth_repository.dart';
import 'package:vi_os/features/settings/data/app_info.dart';
import 'package:vi_os/features/finance/data/ask_providers.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/waiting_entries.dart';
import 'package:vi_os/features/finance/domain/ask.dart';
import 'package:vi_os/features/finance/data/wallet_sync.dart';
import 'package:vi_os/features/finance/domain/wallet_status.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/domain/waiting_entry.dart';
import 'package:vi_os/features/finance/presentation/analytics_widgets.dart';
import 'package:vi_os/core/widgets/lit_tabs.dart';
import 'package:vi_os/features/finance/presentation/month_switcher.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/split/data/split_group_providers.dart';
import 'package:vi_os/features/split/data/supabase_receipt_scanner.dart';
import 'package:vi_os/features/split/domain/receipt.dart';
import 'package:vi_os/features/split/domain/receipt_scanner.dart';
import 'package:vi_os/features/split/domain/split_group.dart';
import 'package:vi_os/features/split/presentation/split_tab_screen.dart';

import '../test/fake_ask.dart';
import '../test/fake_auth_repository.dart';
import '../test/fake_catalog.dart';
import '../test/fake_fitness.dart';
import '../test/fake_split_group_repository.dart';
import 'ask_fixtures.dart';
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
  await _capture(tester, name);
}

Future<void> _capture(WidgetTester tester, String name) async {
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

final _longAnswer = AskAnswer(
  text:
      'You spent \$164.50 on eating out from 1 to 24 October, across 7 '
      'entries.',
  match: AskMatch.exact,
  results: [
    for (final (i, r) in [
      ...totalAnswer.results,
      ...totalAnswer.results,
      ...closestAnswer.results,
    ].cast<AskEntry>().indexed)
      AskEntry(
        transaction: Transaction(
          id: 'long$i',
          categoryId: r.transaction.categoryId,
          amountCents: r.transaction.amountCents,
          date: r.transaction.date,
          location: r.transaction.location,
        ),
        category: r.category,
      ),
  ],
);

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
  SplitGroup(
    id: 'camping',
    name: 'Camping',
    people: _people,
    settledAt: DateTime(2026, 9, 28),
    bills: [_bill('site', 'me', 'Campsite', 18, 4200)],
  ),
];

final _september = FinanceMonth(
  month: DateTime(2026, 9),
  categories: demoMonth.categories,
  transactions: [
    for (final t in demoMonth.transactions)
      t.copyWith(date: DateTime(2026, 9, t.date.day)),
  ],
);

RepeatingEntry _repeat(
  String id,
  String category,
  String title,
  int cents,
  int day,
) => RepeatingEntry(
  id: id,
  categoryId: category,
  amountCents: cents,
  location: title,
  dayOfMonth: day,
  startsMonth: DateTime(2026, 8),
);

/// October with rent, insurance and a paycheck waiting, and one repeat
/// already logged.
final _repeatingMonth = FinanceMonth(
  month: demoMonth.month,
  categories: demoMonth.categories,
  transactions: [
    ...demoMonth.transactions,
    Transaction(
      id: 'gym-oct',
      categoryId: 'care',
      amountCents: 3500,
      date: DateTime(2026, 10, 3),
      location: 'Gym',
      repeatingId: 'gym',
    ),
  ],
  repeating: [
    _repeat('gym', 'care', 'Gym', 3500, 3),
    _repeat('insurance', 'insurance', 'Insurance', 26227, 25),
    _repeat('car', 'car', 'Car loan', 50000, 28),
    _repeat('pay', 'pay', 'Paycheck', 100000, 25),
  ],
);

class _WalletAccess implements WalletAccess {
  _WalletAccess(this.on);

  final bool on;

  @override
  Future<bool> hasAccess() async => on;

  @override
  Future<void> openAccessSettings() async {}
}

class _WalletStatusStore implements WalletStatusStore {
  _WalletStatusStore(this.status);

  final WalletStatus status;

  @override
  Future<WalletStatus> read() async => status;

  @override
  Future<void> save(WalletStatus s) async {}
}

Future<void> _app(
  WidgetTester tester, {
  bool signedIn = true,
  FitnessLog? log,
  FinanceMonth? month,
  bool walletOn = false,

  /// A brand-new account: nothing saved, and the first-run flow still ahead.
  bool fresh = false,

  FinanceRepository? finance,

  /// What the phone holds. The app then queues in front of [finance].
  MemoryFitnessStore? phone,
  FakeAskRepository? ask,
  DateTime Function()? fitnessClock,
}) => _pump(tester, [
  askRepositoryProvider.overrideWithValue(ask ?? FakeAskRepository()),
  walletAccessChannelProvider.overrideWithValue(_WalletAccess(walletOn)),
  walletStatusStoreProvider.overrideWithValue(
    _WalletStatusStore(
      WalletStatus(
        lastAddedAt: DateTime(2026, 10, 24, 14, 14),
        todayDate: DateTime(2026, 10, 24),
        todayCount: 3,
      ),
    ),
  ),
  authRepositoryProvider.overrideWithValue(
    FakeAuthRepository(signedIn: signedIn)
      ..nickname = 'Anna'
      ..first = fresh ? FirstRun.pending : FirstRun.done,
  ),
  appVersionProvider.overrideWith((ref) async => '1.0.0 (build 142)'),
  if (phone != null) ...[
    financePhoneStoreProvider.overrideWithValue(phone),
    serverFinanceRepositoryProvider.overrideWithValue(finance!),
  ] else
    financeRepositoryProvider.overrideWithValue(
      finance ??
          FixtureFinanceRepository(
            fresh
                ? FinanceMonth(
                    month: DateTime(2026, 10),
                    categories: const [],
                    transactions: const [],
                  )
                : month ?? demoMonth,
            firstMonth: fresh ? null : DateTime(2026, 7),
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
    FakeFitnessRepository(log ?? sampleLog()),
  ),
  fakeCatalogOverride,
  fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
  fitnessUserIdProvider.overrideWithValue('test-user'),
  fitnessClockProvider.overrideWithValue(
    fitnessClock ?? () => DateTime(2026, 11, 16, 18, 34),
  ),
]);

/// No signal, except that it says no to an entry whose category is gone.
class _NoSignal extends FixtureFinanceRepository {
  _NoSignal({this.loads = true}) : super(demoMonth);

  /// False when even the month can't be loaded.
  final bool loads;

  @override
  Future<FinanceMonth> loadMonth(DateTime month) => loads
      ? super.loadMonth(month)
      : throw const FinanceFailure('No connection.', offline: true);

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
  }) async => throw FinanceFailure(
    'No connection.',
    offline: categoryId != 'gone',
    permanent: categoryId == 'gone',
  );
}

MemoryFitnessStore _phone(List<(String, String, int)> entries) =>
    MemoryFitnessStore()
      ..values['finance.test-user.waiting'] = jsonEncode([
        for (final (i, (category, place, cents)) in entries.indexed)
          WaitingEntry(
            transaction: Transaction(
              id: 'waiting$i',
              categoryId: category,
              amountCents: cents,
              date: fixtureToday,
              location: place.isEmpty ? null : place,
              createdAt: fixtureToday.add(Duration(hours: 12, minutes: i)),
            ),
          ).toJson(),
      ])
      ..values['finance.test-user.months'] = jsonEncode({
        '2026-10': monthToJson(demoMonth),
      });

/// A lifter with linked, custom and unmatched exercises and eight weeks of
/// back, arms, chest and leg work, for the exercise library screens.
FitnessLog _libraryLog() {
  const lat = Exercise(
    id: 'lat',
    name: 'Wide-Grip Lat Pulldown',
    catalogId: 'Wide-Grip_Lat_Pulldown',
  );
  const row = Exercise(
    id: 'row',
    name: 'Seated Cable Rows',
    catalogId: 'Seated_Cable_Rows',
  );
  const curl = Exercise(
    id: 'curl',
    name: 'Barbell Curl',
    catalogId: 'Barbell_Curl',
  );
  const press = Exercise(
    id: 'press',
    name: 'Barbell Bench Press - Medium Grip',
    catalogId: 'Barbell_Bench_Press_-_Medium_Grip',
  );
  const chin = Exercise(
    id: 'chin',
    name: 'Mixed Grip Chin',
    catalogId: 'Mixed_Grip_Chin',
  );
  const chestRow = Exercise(
    id: 'chestrow',
    name: 'Chest supported row',
    custom: true,
    muscles: ['middle back'],
  );
  const oldLat = Exercise(id: 'oldlat', name: 'Lat pulldown');
  const wideLat = Exercise(id: 'widelat', name: 'Wide lat pulldown');
  const rope = Exercise(id: 'rope', name: 'Rope pushdown');
  const pendulum = Exercise(id: 'pend', name: 'Pendulum squat');
  var n = 0;
  List<SetEntry> sets(int count, double lb, int reps) => [
    for (var i = 0; i < count; i++) set('s${n++}', lb, reps),
  ];
  final monday = DateTime(2026, 11, 16);
  Workout day(int weeksBack, String name, List<ExerciseSets> ex) {
    final at = DateTime(
      monday.year,
      monday.month,
      monday.day - 7 * weeksBack,
      7,
    );
    return Workout(
      id: 'w$weeksBack${name.length}',
      name: name,
      startedAt: at,
      finishedAt: at.add(const Duration(hours: 1)),
      exercises: ex,
    );
  }

  return FitnessLog(
    exercises: const [
      lat, row, curl, press, chin, chestRow, oldLat, wideLat, rope, pendulum, //
    ],
    sessions: [
      day(0, 'Back and biceps', [
        ExerciseSets(exerciseId: 'lat', sets: sets(4, 120, 10)),
        ExerciseSets(exerciseId: 'row', sets: sets(3, 110, 12)),
        ExerciseSets(exerciseId: 'curl', sets: sets(3, 65, 10)),
      ]),
      for (var w = 1; w <= 7; w++) ...[
        day(w, 'Back and biceps', [
          ExerciseSets(exerciseId: 'lat', sets: sets(3 + w % 3, 110.0 + w, 10)),
          ExerciseSets(exerciseId: 'oldlat', sets: sets(2, 100, 12)),
          ExerciseSets(exerciseId: 'widelat', sets: sets(2, 100, 10)),
          ExerciseSets(exerciseId: 'curl', sets: sets(3, 60, 10)),
        ]),
        day(w, 'Chest day', [
          ExerciseSets(exerciseId: 'press', sets: sets(4, 155.0 + 5 * w, 8)),
          ExerciseSets(exerciseId: 'rope', sets: sets(3, 50, 12)),
        ]),
      ],
      day(2, 'Legs', [ExerciseSets(exerciseId: 'pend', sets: sets(4, 90, 10))]),
    ]..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
  );
}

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
      1: find.bySemanticsLabel('Menu'),
      2: find.byTooltip('Add transaction'),
      3: find.byKey(const ValueKey('home header')),
      4: find.byTooltip('Budget'),
      5: find.byTooltip('Split'),
      6: find.byType(MonthPill),
      7: find.byTooltip('Analytics'),
    });

    await _tap(tester, find.byKey(const ValueKey('home header')));
    await _shot(tester, 'breakdown_sheet');
    await tester.tapAt(const Offset(20, 40));
    await tester.pumpAndSettle();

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

    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _shot(tester, 'modules', {
      1: find.text('Fitness'),
      2: find.byTooltip('Settings'),
    });
    await _back(tester);

    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _tap(tester, find.text('Fitness'));
    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _shot(tester, 'modules_fitness', {
      1: find.text('Finance'),
      2: find.byTooltip('Settings'),
    });
    await _tap(tester, find.text('Finance'));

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
    await _shot(tester, 'category_sheet', {1: find.text('Every month')});
    await _back(tester);

    await _tap(tester, find.text('Add to Bills'));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Phone');
    await tester.enterText(find.byKey(const ValueKey('amount')), '45');
    await _shot(tester, 'category_sheet_off', {1: find.text('Every month')});
    await _tap(tester, find.text('Every month'));
    await tester.enterText(find.widgetWithText(TextField, 'Due day'), '8');
    await _shot(tester, 'category_sheet_on', {1: find.text('Add')});
    // Lets the cursor's tap window run out.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('bills due from the budget', (tester) async {
    // The demo month with no bill or debt paid yet.
    await _app(
      tester,
      month: FinanceMonth(
        month: demoMonth.month,
        categories: demoMonth.categories,
        transactions: [
          for (final t in demoMonth.transactions)
            if (demoMonth.category(t.categoryId)?.group
                case != BudgetGroup.bills && != BudgetGroup.debt)
              t,
        ],
      ),
    );
    final card = find.textContaining(RegExp(r'^\d+ due$'));
    await _shot(tester, 'home_bills_due', {1: card});
    await _tap(tester, card);
    await _shot(tester, 'due_sheet_bills', {1: find.text('Log').first});
  });

  testWidgets('no signal, entries waiting', (tester) async {
    await _app(
      tester,
      finance: _NoSignal(),
      phone: _phone([
        ('eat', 'Corner Bistro', 1250),
        ('eat', 'Corner Bistro and Bakery by the Station Square', 640),
        ('charging', '', 1800),
      ]),
    );
    await _shot(tester, 'home_waiting');
    await _tap(tester, find.text('Corner Bistro'));
    await _shot(tester, 'entry_waiting');
  });

  testWidgets('no signal, month from the phone', (tester) async {
    await _app(
      tester,
      finance: _NoSignal(loads: false),
      phone: _phone([('eat', 'Corner Bistro', 1250)]),
    );
    await _shot(tester, 'home_offline');
  });

  testWidgets('no signal, entry refused', (tester) async {
    await _app(
      tester,
      finance: _NoSignal(),
      phone: _phone([('gone', 'Night Market', 2400)]),
    );
    await _shot(tester, 'home_refused');
    await _tap(tester, find.text('Night Market'));
    await _shot(tester, 'entry_refused');
  });

  testWidgets('analytics', (tester) async {
    await _app(
      tester,
      finance: FixtureFinanceRepository(
        analyticsMonth,
        others: analyticsPast,
        firstMonth: DateTime(2026, 5),
      ),
    );
    await _tap(tester, find.byTooltip('Analytics'));
    Finder row(String title) => find.widgetWithText(SpendRow, title);
    Finder tab(String title) =>
        find.descendant(of: find.byType(LitTabs), matching: find.text(title));
    final bars = find.bySemanticsLabel('Bar chart');
    final line = find.bySemanticsLabel('Line chart');
    final week = find.bySemanticsLabel(RegExp('^15–21 October, '));
    await _shot(tester, 'analytics', {
      1: find.text('3 months'),
      2: bars,
      3: row('Eat Out'),
      4: tab('Places'),
    });
    await _tap(tester, bars);
    await _shot(tester, 'analytics_bars', {1: week});
    await _tap(tester, week);
    await _shot(tester, 'analytics_week', {1: find.byType(AmountRow).first});
    await _back(tester);

    await _tap(tester, find.text('3 months'));
    await _shot(tester, 'analytics_3_months_bars', {1: line});
    await _tap(tester, line);
    await _shot(tester, 'analytics_3_months');
    await _tap(tester, find.text('6 months'));
    await _shot(tester, 'analytics_6_months', {
      1: find.bySemanticsLabel(RegExp('^September, ')),
    });
    await _tap(tester, bars);
    await _shot(tester, 'analytics_6_months_bars');
    await _tap(tester, line);

    await _tap(tester, find.text('This month'));
    await _tap(tester, tab('Places'));
    await _shot(tester, 'analytics_places', {3: row('Corner Bistro')});
    await _tap(tester, row('Corner Bistro'));
    await _shot(tester, 'analytics_place', {1: find.byType(AmountRow).first});
    await _tap(tester, find.byType(AmountRow).first);
    await _shot(tester, 'analytics_entry');
    await _back(tester);
    await _back(tester);

    await _tap(tester, tab('Categories'));
    await _tap(tester, find.text('See all'));
    await _shot(tester, 'analytics_categories', {1: find.text('Show less')});
    await _tap(tester, find.text('Show less'));
    await _tap(tester, row('Eat Out'));
    await _shot(tester, 'analytics_category', {
      1: find.byType(AmountRow).first,
    });
    await _back(tester);

    await _tap(tester, find.text('October'));
    await _shot(tester, 'analytics_month_sheet', {
      1: find.text('September 2026'),
    });
    await _tap(tester, find.text('September 2026'));
    await _shot(tester, 'analytics_past');
  });

  testWidgets('analytics, ask', (tester) async {
    final ask = FakeAskRepository()..next = _longAnswer;
    await _app(
      tester,
      finance: FixtureFinanceRepository(analyticsMonth, others: analyticsPast),
      ask: ask,
    );
    await _tap(tester, find.byTooltip('Analytics'));
    const compare = 'How much did I spend this month compared with last?';
    await _shot(tester, 'ask_button', {1: find.text('Ask')});
    await _tap(tester, find.text('Ask'));
    await _shot(tester, 'ask_sheet', {
      1: find.text(compare),
      2: find.textContaining('How it works'),
      3: find.byType(TextField),
    });

    await _tap(tester, find.textContaining('How it works'));
    await _shot(tester, 'ask_how', {1: find.text('Got it')});
    await _tap(tester, find.text('Got it'));

    final hold = Completer<void>();
    ask.hold = hold.future;
    await tester.tap(find.text(compare));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    // Not _shot: the shimmer never settles.
    await _capture(tester, 'ask_looking');
    ask.hold = null;
    hold.complete();
    await _shot(tester, 'ask_answer', {
      1: find.byType(AmountRow).first,
      2: find.text('Show all 7'),
      3: find.byTooltip('Back'),
    });
    await _tap(tester, find.text('Show all 7'));
    await _shot(tester, 'ask_answer_all', {1: find.text('Show less')});

    Future<void> followUp(
      String question,
      String name, {
      AskAnswer? answer,
      AskError? error,
      Map<int, Object> hot = const {},
    }) async {
      ask
        ..next = answer ?? ask.next
        ..failWith = error;
      await tester.enterText(find.byType(TextField), question);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await _shot(tester, name, hot);
    }

    await followUp(
      'When did I have fish?',
      'ask_split',
      answer: splitAnswer,
      hot: {1: find.widgetWithText(AmountRow, 'Lake Grill')},
    );
    await followUp(
      'How much did I spend at Blue Door?',
      'ask_closest',
      answer: closestAnswer,
    );
    await followUp('and last month?', 'ask_offline', error: AskError.offline);
    await followUp('and last month?', 'ask_failed', error: AskError.failed);
    await followUp('and last month?', 'ask_limit', error: AskError.dailyLimit);
    await _tap(tester, find.byTooltip('Back'));
    await _tap(tester, find.text('Ask'));
    await _shot(tester, 'ask_charts_again', {
      1: find.text('Back to your chat'),
    });
  });

  testWidgets('analytics, without ask', (tester) async {
    await _app(
      tester,
      finance: FixtureFinanceRepository(analyticsMonth, others: analyticsPast),
      ask: FakeAskRepository(enabled: false),
    );
    await _tap(tester, find.byTooltip('Analytics'));
    await _shot(tester, 'analytics_no_ask');
  });

  testWidgets('analytics, nothing logged', (tester) async {
    await _app(tester, finance: FixtureFinanceRepository(freshMonth));
    await _tap(tester, find.byTooltip('Analytics'));
    await _shot(tester, 'analytics_empty');
  });

  testWidgets('analytics, under two months', (tester) async {
    await _app(tester, finance: FixtureFinanceRepository(demoMonth));
    await _tap(tester, find.byTooltip('Analytics'));
    await _shot(tester, 'analytics_short');
  });

  testWidgets('analytics, large amounts', (tester) async {
    await _app(tester, finance: FixtureFinanceRepository(worstMonth));
    await _tap(tester, find.byTooltip('Analytics'));
    await _shot(tester, 'analytics_worst');
  });

  testWidgets('analytics, loading and failed', (tester) async {
    final hold = Completer<void>();
    final repository = FixtureFinanceRepository(demoMonth);
    await _app(tester, finance: repository);
    repository.hold = hold.future;
    await tester.tap(find.byTooltip('Analytics'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    // Not _shot: the shimmer never settles.
    await _capture(tester, 'analytics_loading');
    repository
      ..failWith = "Couldn't load your spending. Check your connection."
      ..hold = null;
    hold.complete();
    await _tap(tester, find.byTooltip('Home'));
    await _tap(tester, find.byTooltip('Analytics'));
    await _shot(tester, 'analytics_error');
  });

  testWidgets('first run', (tester) async {
    await _app(tester, fresh: true);
    await _shot(tester, 'first_run_income_empty', {
      1: find.byType(TextField),
      2: find.text('Skip for now'),
    });
    await tester.enterText(find.byType(TextField), '4200');
    await tester.pump(const Duration(milliseconds: 400));
    await _shot(tester, 'first_run_income', {
      1: find.text('Next'),
      2: find.text('Skip for now'),
    });

    await _tap(tester, find.text('Next'));
    await _shot(tester, 'first_run_split_choice', {
      1: find.text('70 / 20 / 10'),
      2: find.text('Use this split'),
      3: find.text("I'll set my own"),
    });
    await _tap(tester, find.text('Use this split'));
    await _shot(tester, 'first_run_starter_budget', {
      1: find.byTooltip('More Bills'),
      2: find.text('Use this budget'),
      3: find.text('Skip'),
      4: find.byTooltip('More Savings'),
    });

    await _tap(tester, find.byTooltip('More Savings'));
    await _shot(tester, 'first_run_starter_budget_over', {
      1: find.byTooltip('Less Savings'),
    });
    await _tap(tester, find.byTooltip('Less Savings'));
    await _tap(tester, find.text('Use this budget'));

    for (var stop = 1; stop <= 6; stop++) {
      // Home settles and the spotlight arrives before the shot.
      await tester.pump(Motion.settle + Motion.medium);
      await _shot(tester, 'first_run_tour_$stop', {
        1: find.text(stop == 6 ? 'Done' : 'Next'),
        2: find.text('End tour'),
        if (stop > 1) 3: find.text('Back'),
      });
      if (stop < 6) await _tap(tester, find.text('Next'));
    }
  });

  testWidgets('first run own budget', (tester) async {
    await _app(tester, fresh: true);
    await tester.enterText(find.byType(TextField), '4200');
    await tester.pump(const Duration(milliseconds: 400));
    await _tap(tester, find.text('Next'));
    await _tap(tester, find.text("I'll set my own"));
    for (var stop = 1; stop <= 6; stop++) {
      await tester.pump(Motion.settle + Motion.medium);
      if (stop < 6) {
        await _tap(tester, find.text('Next'));
      } else {
        await _tap(tester, find.text('Done'));
      }
    }
    await _shot(tester, 'first_run_own_home', {1: find.byTooltip('Budget')});
    await _tap(tester, find.byTooltip('Budget'));
    await _shot(tester, 'first_run_own_budget', {1: find.text('Income')});
  });

  testWidgets('repeating entries', (tester) async {
    await _app(tester, month: _repeatingMonth);
    await _shot(tester, 'home_due', {1: find.text('2 due · 1 expected')});
    await _tap(tester, find.text('2 due · 1 expected'));
    await _shot(tester, 'due_sheet', {1: find.text('Log').first});
    await _tap(tester, find.text('Log').first);
    await _shot(tester, 'due_sheet_logged', {1: find.text('Undo')});
    await tester.tapAt(const Offset(20, 40));
    await tester.pumpAndSettle();

    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _tap(tester, find.byTooltip('Settings'));
    await _tap(tester, find.text('Repeating entries'));
    await _shot(tester, 'repeating', {1: find.text('Gym')});
    await _tap(tester, find.text('Gym'));
    await _shot(tester, 'entry_repeating', {1: find.text('Every month')});
  });

  testWidgets('repeating entries, none', (tester) async {
    await _app(tester);
    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _tap(tester, find.byTooltip('Settings'));
    await _tap(tester, find.text('Repeating entries'));
    await _shot(tester, 'repeating_empty');
  });

  testWidgets('wallet payments', (tester) async {
    await _app(tester, month: walletMonth);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await tester.pumpAndSettle();
    await _shot(tester, 'home_wallet', {1: find.text('Blue Bottle Coffee')});

    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _tap(tester, find.byTooltip('Settings'));
    await _shot(tester, 'settings_off', {
      1: find.text('Anna'),
      2: find.text('Open on'),
      3: find.text('How it works'),
      4: find.text('Check for updates'),
      5: find.text('Replay intro'),
      6: find.text('Repeating entries'),
    });

    await _tap(tester, find.text('Open on'));
    await _shot(tester, 'settings_open_on', {1: find.text('Fitness')});
    await _tap(tester, find.text('Open on'));

    await _tap(tester, find.text('How it works'));
    await _shot(tester, 'how_it_works', {1: find.text('Done')});
    await _back(tester);

    await _tap(tester, find.text('Anna'));
    await _shot(tester, 'nickname_sheet', {1: find.text('Save')});
    await _back(tester);
    await _back(tester);
  });

  testWidgets('wallet payments on', (tester) async {
    await _app(tester, month: walletMonth, walletOn: true);
    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _tap(tester, find.byTooltip('Settings'));
    await _shot(tester, 'settings_on');
  });

  testWidgets('split a bill', (tester) async {
    await _app(tester);
    await _tap(tester, find.byTooltip('Split'));
    await _shot(tester, 'split_tab', {
      1: find.byTooltip('Add a bill'),
      2: find.text('Weekend trip'),
      3: find.text('New group'),
    });

    await _tap(tester, find.byTooltip('Add a bill'));
    await _shot(tester, 'split_add_sheet', {
      1: find.text('Scan receipt'),
      2: find.text('Choose a photo'),
      3: find.text('Type it in'),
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
    await _back(tester);

    await _tap(tester, find.text('Settled'));
    await _tap(tester, find.text('Camping'));
    await _tap(tester, find.byTooltip('Group options'));
    await _shot(tester, 'group_settled_menu', {1: find.text('Delete')});
  });

  testWidgets('fitness', (tester) async {
    await _app(tester);
    await _tap(tester, find.bySemanticsLabel('Menu'));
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

  testWidgets('fitness, a workout left open overnight', (tester) async {
    var now = DateTime(2026, 11, 16, 18, 24);
    await _app(tester, fitnessClock: () => now);
    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _tap(tester, find.text('Fitness'));
    await _tap(tester, find.byTooltip('Record'));
    await _tap(tester, find.text('Chest day'));
    now = DateTime(2026, 11, 16, 19, 12);
    await _tap(tester, find.text('Log set 1'));
    now = DateTime(2026, 11, 17, 6, 4);
    await _tap(tester, find.text('Finish'));
    await _shot(tester, 'finish_overnight', {1: find.text('Duration')});
    await _tap(tester, find.text('Duration'));
    await _shot(tester, 'finish_duration');
  });

  testWidgets('fitness, repeat cards with matched exercises', (tester) async {
    await _app(tester, log: _libraryLog());
    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _tap(tester, find.text('Fitness'));
    await _shot(tester, 'activities_library');
    await _tap(tester, find.byTooltip('Progress'));
    await _shot(tester, 'progress_library');
    await _tap(tester, find.byTooltip('Activities'));
    await _tap(tester, find.byTooltip('Record'));
    await _shot(tester, 'record_cards', {
      1: find.textContaining('Back and biceps').first,
    });
    await tester.enterText(find.byType(TextField), 'ch');
    await tester.pumpAndSettle();
    await _shot(tester, 'record_cards_typed', {
      1: find.textContaining('Chest day').first,
    });
  });

  testWidgets('fitness, a new workout', (tester) async {
    await _app(tester);
    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _tap(tester, find.text('Fitness'));
    await _tap(tester, find.byTooltip('Record'));
    await tester.enterText(find.byType(TextField), 'Back day');
    await tester.pumpAndSettle();
    await _shot(tester, 'record_new', {1: find.text('Start “Back day”')});
    await _tap(tester, find.text('Start “Back day”'));
    await _shot(tester, 'workout_empty', {1: find.text('Add exercise')});
  });

  testWidgets('fitness, exercise library', (tester) async {
    await _app(tester, log: _libraryLog());
    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _tap(tester, find.text('Fitness'));

    final card = find.textContaining('Match your');
    await _shot(tester, 'activities_match', {1: card});
    await _tap(tester, card);
    final accept = find.byWidgetPredicate(
      (w) => w is IconButton && (w.tooltip ?? '').endsWith('for Rope pushdown'),
    );
    await _shot(tester, 'match_list', {
      1: find.text('Rope pushdown'),
      2: accept,
    });

    await _tap(tester, find.text('Lat pulldown'));
    await _shot(tester, 'match_choices');
    await _back(tester);
    await _tap(tester, find.text('Wide lat pulldown'));
    await _shot(tester, 'match_merge');
    await _back(tester);
    await _back(tester);

    await _tap(tester, find.byTooltip('Progress'));
    final exercises = find.text('Exercises');
    await tester.scrollUntilVisible(
      exercises,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await _shot(tester, 'progress_exercises', {1: exercises});

    await _tap(tester, exercises);
    await _shot(tester, 'exercises', {
      1: find.text('Back'),
      2: find.text('Custom'),
    });
    await _tap(tester, find.text('Custom'));
    await _shot(tester, 'exercises_custom', {1: find.text('Core')});
    await _tap(tester, find.text('Core'));
    await _shot(tester, 'exercises_custom_empty');
    await _tap(tester, find.byTooltip('Back to body parts'));
    await _tap(tester, find.text('All'));
    await _tap(tester, find.text('Back'));
    await _shot(tester, 'exercises_group', {1: find.text('Middle back')});
    await _tap(tester, find.text('Middle back'));
    await _shot(tester, 'exercises_middle_back', {
      1: find.text('Mixed Grip Chin'),
    });
    await _tap(tester, find.text('Mixed Grip Chin'));
    await _shot(tester, 'exercise_sheet', {1: find.text('Muscles')});
    await _tap(tester, find.text('Muscles'));
    await _shot(tester, 'fix_muscles', {1: find.text('Back')});
    await _tap(tester, find.text('Back'));
    await _shot(tester, 'fix_muscles_back', {1: find.text('Done')});
    await _tap(tester, find.text('Done'));
    await _tap(tester, find.text('Save'));
    await _tap(tester, find.byTooltip('Back to back'));
    await _tap(tester, find.byTooltip('Back to body parts'));
    await _back(tester);
    await _tap(tester, find.byTooltip('Activities'));

    await _tap(tester, find.byTooltip('Record'));
    await tester.enterText(find.byType(TextField), 'Back and biceps');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Repeat Back and biceps'));
    await _tap(tester, find.byTooltip('Next exercise'));
    await _tap(tester, find.byTooltip('Next exercise'));
    await _tap(tester, find.byTooltip('Add exercise'));
    await _shot(tester, 'picker_tiles', {1: find.text('Back')});
    await _tap(tester, find.text('Back'));
    await _shot(tester, 'picker_group', {1: find.text('Lats')});
    await _tap(tester, find.text('Lats'));
    await _shot(tester, 'picker_group_lats');
    await _tap(tester, find.byTooltip('Back to back'));
    await tester.enterText(find.byType(TextField), 'pulldown');
    await tester.pumpAndSettle();
    await _shot(tester, 'picker_typing');
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Back to body parts'));
    await _tap(tester, find.text('Chest'));
    await _shot(tester, 'picker_chest', {1: find.text('Upper')});
    await _tap(tester, find.byTooltip('Back to body parts'));
    await _tap(tester, find.text('Shoulders'));
    await _shot(tester, 'picker_shoulders', {1: find.text('Side delts')});
    await _tap(tester, find.byTooltip('Back to body parts'));
    await _tap(tester, find.text('Arms'));
    await _shot(tester, 'picker_arms', {1: find.text('Biceps')});
    await _tap(tester, find.byTooltip('Back to body parts'));
    await _tap(tester, find.text('Legs'));
    await _shot(tester, 'picker_legs', {1: find.text('Quads')});
    await _tap(tester, find.byTooltip('Back to body parts'));
    await tester.enterText(find.byType(TextField), 'Cable pullover');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Add “Cable pullover” as your own'));
    await _shot(tester, 'tag_sheet', {
      1: find.text('Chest'),
      2: find.text('Skip'),
    });
    await _tap(tester, find.text('Chest'));
    await _shot(tester, 'tag_chest', {1: find.text('Mid')});
    await _tap(tester, find.text('Mid'));
    await _tap(tester, find.text('Done'));
    await _shot(tester, 'tag_picked', {1: find.text('Save')});
  });
}
