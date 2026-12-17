import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/split/data/split_group_providers.dart';
import 'package:vi_os/features/split/presentation/split_tab_screen.dart';
import 'package:vi_os/features/split/domain/split_group.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';
import '../../fake_split_group_repository.dart';

List<SplitGroup> _many(int n) => [
  for (var i = 0; i < n; i++)
    SplitGroup(
      id: 'g$i',
      name: 'Anna and Ben weekend trip to the lake house number $i',
      people: const [
        GroupPerson(id: 'me', name: '', isMe: true),
        GroupPerson(id: 'anna', name: 'Anna'),
      ],
      bills: const [],
    ),
];

Future<void> _pump(
  WidgetTester tester, {
  required double textScale,
  bool reduced = false,
}) async {
  const size = Size(320, 640);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true),
        ),
        financeRepositoryProvider.overrideWithValue(
          FixtureFinanceRepository(demoMonth),
        ),
        todayProvider.overrideWithValue(fixtureToday),
        splitGroupRepositoryProvider.overrideWithValue(
          FakeSplitGroupRepository(_many(15)),
        ),
        receiptPhotoProvider.overrideWithValue(
          (_) async => Uint8List.fromList([1]),
        ),
      ],
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduced,
        ),
        child: const ViosApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Split'));
  await tester.pumpAndSettle();
}

void main() {
  for (final (scale, reduced) in [(1.0, false), (2.0, false), (2.0, true)]) {
    testWidgets('Add a bill: 15 groups, 320dp, ${scale * 100}% text'
        '${reduced ? ', reduced motion' : ''}', (tester) async {
      await _pump(tester, textScale: scale, reduced: reduced);
      expect(tester.takeException(), isNull);

      // The last group row can be scrolled clear of the FAB.
      final fab = tester.getRect(find.byType(FloatingActionButton));
      final last = find.textContaining('number 14');
      for (var i = 0; i < 8; i++) {
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -3000),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(last).bottom,
        lessThanOrEqualTo(fab.top),
        reason: 'last row ends above the FAB at end of scroll',
      );

      await tester.tap(find.byTooltip('Add a bill'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final t in ['Scan receipt', 'Choose a photo', 'Type it in']) {
        expect(find.text(t), findsOneWidget);
        expect(tester.getRect(find.text(t)).right, lessThanOrEqualTo(320));
      }
      // Sheet closes and the FAB is usable again.
      await tester.tap(find.text('Type it in'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
