import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/split/data/split_group_providers.dart';
import 'package:vi_os/features/split/domain/split_draft.dart';
import 'package:vi_os/features/split/domain/split_group.dart';
import 'package:vi_os/features/split/presentation/group_bill.dart';
import 'package:vi_os/features/split/presentation/split_tab_screen.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';
import '../../fake_split_group_repository.dart';

const _people = [
  GroupPerson(id: 'me', name: '', isMe: true),
  GroupPerson(id: 'anna', name: 'Anna'),
  GroupPerson(id: 'ben', name: 'Ben'),
];

SplitGroup _trip({bool settled = false}) => SplitGroup(
  id: 'trip',
  name: 'Weekend trip',
  people: _people,
  settledAt: settled ? DateTime(2026, 10, 30) : null,
  bills: [
    GroupBill(
      id: 'gas',
      paidBy: 'me',
      place: 'Gas',
      date: DateTime(2026, 10, 24),
      shares: const {'me': 1600, 'anna': 1600, 'ben': 1600},
      draft: const {
        'mode': 'even',
        'place': 'Gas',
        'bill': 4800,
        'people': ['', 'Anna', 'Ben'],
        'personIds': ['me', 'anna', 'ben'],
      },
    ),
  ],
);

Future<FakeSplitGroupRepository> _pump(
  WidgetTester tester, {
  List<SplitGroup>? groups,
  FixtureFinanceRepository? finance,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repository = FakeSplitGroupRepository(groups ?? [_trip()]);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true),
        ),
        financeRepositoryProvider.overrideWithValue(
          finance ?? FixtureFinanceRepository(demoMonth),
        ),
        todayProvider.overrideWithValue(fixtureToday),
        splitGroupRepositoryProvider.overrideWithValue(repository),
        receiptPhotoProvider.overrideWithValue(
          (_) async => Uint8List.fromList([1]),
        ),
      ],
      child: const ViosApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Split'));
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.last);
  await tester.pumpAndSettle();
  await tester.tap(finder.last);
  await tester.pumpAndSettle();
}

Future<void> _openEdit(WidgetTester tester) async {
  await _tap(tester, find.byTooltip('Group options'));
  await _tap(tester, find.text('Edit'));
}

void main() {
  testWidgets('a group shows who pays whom and how it adds up', (tester) async {
    await _pump(tester);
    expect(find.text('Weekend trip'), findsOneWidget);
    expect(find.text('owed to you'), findsOneWidget);

    await _tap(tester, find.text('Weekend trip'));
    expect(find.text(r'$32.00'), findsOneWidget);
    expect(find.text('Owed to you by 2 people.'), findsOneWidget);
    expect(find.text('Anna pays you'), findsOneWidget);
    expect(find.text('Ben pays you'), findsOneWidget);

    await _tap(tester, find.text('Ben pays you'));
    expect(find.text(r'$16.00 to you.'), findsOneWidget);
    expect(find.text('Gas'), findsOneWidget);
  });

  testWidgets('a new bill skips the people and lands in the group', (
    tester,
  ) async {
    final repository = await _pump(tester);
    await _tap(tester, find.text('Weekend trip'));
    await _tap(tester, find.text('Add a bill'));
    expect(find.text('Add to Weekend trip'), findsOneWidget);

    // Ben's off this one, and Anna paid.
    await _tap(tester, find.bySemanticsLabel('Ben').first);
    await _tap(tester, find.bySemanticsLabel('Anna').last);
    await _tap(tester, find.text('Type it in'));
    await _tap(tester, find.text('Split evenly'));

    expect(find.text('People, with you'), findsNothing);
    await _tap(tester, find.text('Bill, with tax'));
    await tester.enterText(find.byType(TextField).last, '30.00');
    await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
    await _tap(tester, find.text('Next: who owes what'));

    expect(find.text('You owe Anna. The bill was \$30.00.'), findsOneWidget);
    await _tap(tester, find.text('Add to Weekend trip'));

    final bill = repository.groups.single.bills.last;
    expect(bill.paidBy, 'anna');
    expect(bill.shares, {'me': 1500, 'anna': 1500});
    // Back on the group: it was +$32.00, and now $15.00 is owed to Anna.
    expect(find.text(r'$17.00'), findsOneWidget);
  });

  testWidgets('a bill can be deleted, undone and edited', (tester) async {
    final repository = await _pump(tester);
    await _tap(tester, find.text('Weekend trip'));
    await _tap(tester, find.text('1 bill'));
    expect(find.text(r'$32.00'), findsOneWidget);
    expect(find.text('you lent'), findsOneWidget);

    await _tap(tester, find.text('Gas'));
    await _tap(tester, find.text('Delete bill'));
    expect(repository.groups.single.bills, isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repository.groups.single.bills.single.id, 'gas');

    await _tap(tester, find.text('Gas'));
    await _tap(tester, find.text('Edit bill'));
    await _tap(tester, find.text('Next'));
    await _tap(tester, find.text('Bill, with tax'));
    await tester.enterText(find.byType(TextField).last, '60.00');
    await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
    await _tap(tester, find.text('Next: who owes what'));
    await _tap(tester, find.text('Save changes'));
    final bill = repository.groups.single.bills.single;
    expect(bill.id, 'gas');
    expect(bill.date, DateTime(2026, 10, 24));
    expect(bill.totalCents, 6000);
  });

  testWidgets('settled is read-only until it is reopened', (tester) async {
    final repository = await _pump(tester);
    await _tap(tester, find.text('Weekend trip'));
    await _tap(tester, find.text('Mark settled'));
    expect(repository.groups.single.settled, isTrue);
    expect(find.text('Add a bill'), findsNothing);

    await _tap(tester, find.text('1 bill'));
    await _tap(tester, find.text('Gas'));
    expect(find.text('Edit bill'), findsNothing);
    expect(find.text('Delete bill'), findsNothing);
    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();
    await _tap(tester, find.byType(BackButton));

    // The "settled" snackbar sits over the button until it times out.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Reopen group'));
    expect(repository.groups.single.settled, isFalse);
    expect(find.text('Add a bill'), findsOneWidget);
  });

  testWidgets('Split evenly takes the items as the bill, and back undoes it', (
    tester,
  ) async {
    await _pump(tester);
    await _tap(tester, find.text('Weekend trip'));
    await _tap(tester, find.text('Add a bill'));
    await _tap(tester, find.text('Type it in'));
    await tester.enterText(find.byType(TextField).at(0), 'Fries');
    await tester.enterText(find.byType(TextField).at(1), '9.00');
    await _tap(tester, find.text('Add item'));

    await _tap(tester, find.text('Split evenly'));
    expect(find.text(r'$3.00'), findsOneWidget);

    await _tap(tester, find.byType(BackButton));
    expect(find.text('Next: who had what'), findsOneWidget);
    expect(find.text(r'$9.00'), findsWidgets);
  });

  testWidgets('settled groups sit under their own tab', (tester) async {
    await _pump(tester, groups: [_trip(settled: true)]);
    expect(find.text('Weekend trip'), findsNothing);
    // Side by side, not stacked.
    expect(
      tester.getCenter(find.text('Open')).dy,
      tester.getCenter(find.text('Settled')).dy,
    );
    await _tap(tester, find.text('Settled'));
    expect(find.text('Weekend trip'), findsOneWidget);
    expect(find.text('in all'), findsOneWidget);
  });

  testWidgets('a new group starts with its people', (tester) async {
    final repository = await _pump(tester, groups: []);
    await _tap(tester, find.text('New group'));
    await tester.enterText(find.byType(TextField).first, 'Roommates');
    await tester.enterText(find.byType(TextField).last, 'Anna');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Start group'));
    expect(repository.groups.single.people.map((p) => p.name), ['', 'Anna']);
    expect(find.text('No bills yet.'), findsOneWidget);

    // Nothing to read yet, so Add a bill is all there is.
    expect(find.text(r'$0.00'), findsNothing);
    expect(find.text('Share totals'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Add a bill'), findsOneWidget);
  });

  group('a save that reached the server but never answered', () {
    const lost = "Supabase didn't respond. Try again.";

    Future<void> type(WidgetTester tester, int field, String text) async {
      await tester.enterText(find.byType(TextField).at(field), text);
      await tester.pumpAndSettle();
    }

    List<String> names(SplitGroup group) => [
      for (final p in group.people) p.name,
    ];

    testWidgets('a new bill is added once, with the latest values', (
      tester,
    ) async {
      final repository = await _pump(tester);
      await _tap(tester, find.text('Weekend trip'));
      await _tap(tester, find.text('Add a bill'));
      await _tap(tester, find.text('Type it in'));
      await _tap(tester, find.text('Split evenly'));
      Future<void> bill(String amount) async {
        await _tap(tester, find.text('Bill, with tax'));
        await tester.enterText(find.byType(TextField).last, amount);
        await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
        await _tap(tester, find.text('Next: who owes what'));
      }

      await bill('30.00');
      repository.failAfterSaving = lost;
      await _tap(tester, find.text('Add to Weekend trip'));
      expect(find.text(lost), findsOneWidget);
      // The message sits over the buttons until it times out.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await bill('45.00');
      repository.failAfterSaving = null;
      await _tap(tester, find.text('Add to Weekend trip'));

      final bills = repository.groups.single.bills;
      expect(bills, hasLength(2));
      expect(bills.last.totalCents, 4500);
    });

    testWidgets('a new group is started once, with the latest names', (
      tester,
    ) async {
      final repository = await _pump(tester, groups: []);
      await _tap(tester, find.text('New group'));
      await type(tester, 0, 'Flat');
      await type(tester, 1, 'Anna');
      await _tap(tester, find.text('Add someone'));
      await type(tester, 2, 'Ben');
      repository.failAfterSaving = lost;
      await _tap(tester, find.text('Start group'));
      expect(find.text(lost), findsOneWidget);

      await type(tester, 1, 'Ann');
      await _tap(tester, find.byTooltip('Remove Ben'));
      repository.failAfterSaving = null;
      await _tap(tester, find.text('Start group'));

      expect(names(repository.groups.single), ['', 'Ann']);
    });

    testWidgets('people are added once, with the latest names', (tester) async {
      final repository = await _pump(tester);
      await _tap(tester, find.text('Weekend trip'));
      await _openEdit(tester);
      await _tap(tester, find.text('Add someone'));
      await type(tester, 3, 'Cleo');
      await _tap(tester, find.text('Add someone'));
      await type(tester, 4, 'Dan');
      repository.failAfterSaving = lost;
      await _tap(tester, find.text('Save changes'));
      expect(find.text(lost), findsOneWidget);

      await type(tester, 3, 'Cleopatra');
      await _tap(tester, find.byTooltip('Remove Dan'));
      repository.failAfterSaving = null;
      await _tap(tester, find.text('Save changes'));

      expect(names(repository.groups.single), ['', 'Anna', 'Ben', 'Cleopatra']);
    });

    testWidgets('an edit put back the way it was can still be saved', (
      tester,
    ) async {
      final repository = await _pump(tester);
      await _tap(tester, find.text('Weekend trip'));
      await _openEdit(tester);
      await type(tester, 1, 'Annie');
      await _tap(tester, find.text('Add someone'));
      await type(tester, 3, 'Cleo');
      repository.failAfterSaving = lost;
      await _tap(tester, find.text('Save changes'));

      await type(tester, 1, 'Anna');
      await _tap(tester, find.byTooltip('Remove Cleo'));
      repository.failAfterSaving = null;
      await _tap(tester, find.text('Save changes'));

      expect(names(repository.groups.single), ['', 'Anna', 'Ben']);
    });
  });

  testWidgets('Save changes waits for a change', (tester) async {
    await _pump(tester);
    await _tap(tester, find.text('Weekend trip'));
    await _openEdit(tester);

    FilledButton save() =>
        tester.widget(find.widgetWithText(FilledButton, 'Save changes'));
    expect(save().onPressed, isNull);

    await tester.enterText(find.byType(TextField).first, 'Long weekend');
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);

    await tester.enterText(find.byType(TextField).first, 'Weekend trip');
    await tester.pumpAndSettle();
    expect(save().onPressed, isNull);
  });

  testWidgets('someone added by accident can be removed', (tester) async {
    final repository = await _pump(tester, groups: []);
    await _tap(tester, find.text('New group'));
    // One person left has nothing to remove them with.
    expect(find.byIcon(Icons.close), findsNothing);

    await _tap(tester, find.text('Add someone'));
    await tester.enterText(find.byType(TextField).first, 'Roommates');
    await tester.enterText(find.byType(TextField).at(1), 'Oops');
    await tester.enterText(find.byType(TextField).at(2), 'Anna');
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Remove Oops'));

    expect(find.text('Oops'), findsNothing);
    expect(find.text('Anna'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);
    await _tap(tester, find.text('Start group'));
    expect(repository.groups.single.people.map((p) => p.name), ['', 'Anna']);
  });

  testWidgets('a group can be renamed and its people changed', (tester) async {
    final repository = await _pump(tester);
    await _tap(tester, find.text('Weekend trip'));
    await _openEdit(tester);

    await tester.enterText(find.byType(TextField).first, 'Long weekend');
    await tester.enterText(find.widgetWithText(TextField, 'Anna'), 'Annie');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Add someone'));
    await tester.enterText(find.byType(TextField).last, 'Cara');
    await tester.pumpAndSettle();

    // Ben is on the bill, so he stays until he's taken off it.
    await _tap(tester, find.byTooltip('Remove Ben'));
    expect(find.text('Ben is on a bill. Take them off it first.'), findsOne);
    expect(find.text('Ben'), findsOneWidget);

    await _tap(tester, find.text('Save changes'));
    final group = repository.groups.single;
    expect(group.name, 'Long weekend');
    expect(group.people.map((p) => p.name), ['', 'Annie', 'Ben', 'Cara']);
    // The header, and the share card hidden behind it.
    expect(find.text('Long weekend'), findsNWidgets(2));
  });

  testWidgets('someone not on a bill can leave the group', (tester) async {
    final trip = _trip();
    final repository = await _pump(
      tester,
      groups: [
        SplitGroup(
          id: trip.id,
          name: trip.name,
          people: [
            ...trip.people,
            const GroupPerson(id: 'c', name: 'Cara'),
          ],
          bills: trip.bills,
        ),
      ],
    );
    await _tap(tester, find.text('Weekend trip'));
    await _openEdit(tester);
    await _tap(tester, find.byTooltip('Remove Cara'));
    await _tap(tester, find.text('Save changes'));
    expect(repository.groups.single.people.map((p) => p.name), [
      '',
      'Anna',
      'Ben',
    ]);
  });

  testWidgets('deleting a group asks first, then goes back to the list', (
    tester,
  ) async {
    final repository = await _pump(tester);
    await _tap(tester, find.text('Weekend trip'));

    await _tap(tester, find.byTooltip('Group options'));
    await _tap(tester, find.text('Delete'));
    expect(
      find.text("Its bill goes with it. This can't be undone."),
      findsOneWidget,
    );
    await _tap(tester, find.text('Cancel'));
    expect(repository.groups, hasLength(1));

    await _tap(tester, find.byTooltip('Group options'));
    await _tap(tester, find.text('Delete'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Delete group'));
    expect(repository.groups, isEmpty);
    expect(find.text('This group is gone'), findsNothing);
    expect(find.text('New group'), findsOneWidget);
    expect(find.text('Weekend trip deleted'), findsOneWidget);
  });

  testWidgets('a settled group can be deleted but not edited', (tester) async {
    final repository = await _pump(tester, groups: [_trip(settled: true)]);
    await _tap(tester, find.text('Settled'));

    await tester.drag(find.text('Weekend trip'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Edit group'), findsNothing);

    await _tap(tester, find.text('Weekend trip'));
    await _tap(tester, find.byTooltip('Group options'));
    expect(find.text('Edit'), findsNothing);
    await _tap(tester, find.text('Delete'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Delete group'));
    expect(repository.groups, isEmpty);
    expect(find.text('Nothing settled yet.'), findsOneWidget);
    expect(find.text('Weekend trip deleted'), findsOneWidget);
  });

  testWidgets('swiping a settled group left deletes it, with Undo', (
    tester,
  ) async {
    final repository = await _pump(tester, groups: [_trip(settled: true)]);
    await _tap(tester, find.text('Settled'));

    await tester.drag(find.text('Weekend trip'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Weekend trip'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Weekend trip'), findsOneWidget);
    expect(repository.groups.single.settled, isTrue);

    await tester.drag(find.text('Weekend trip'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.pump(Motion.undo);
    await tester.pumpAndSettle();
    expect(repository.groups, isEmpty);
    expect(find.text('Nothing settled yet.'), findsOneWidget);
  });

  testWidgets('swiping a group right edits it and left deletes it', (
    tester,
  ) async {
    final repository = await _pump(tester);

    await tester.drag(find.text('Weekend trip'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Save changes'), findsOneWidget);
    await _tap(tester, find.byType(BackButton));

    // Gone at once with no question, and nothing's deleted while Undo is up.
    await tester.drag(find.text('Weekend trip'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Weekend trip'), findsNothing);
    expect(find.text('Weekend trip deleted'), findsOneWidget);
    expect(repository.groups, hasLength(1));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Weekend trip'), findsOneWidget);
    expect(repository.groups, hasLength(1));

    // Left alone, Undo passes and the group really goes.
    await tester.drag(find.text('Weekend trip'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.pump(Motion.undo);
    await tester.pumpAndSettle();
    expect(repository.groups, isEmpty);
    expect(find.text('Weekend trip'), findsNothing);
  });

  testWidgets('a group that fails to delete stays in the list', (tester) async {
    final repository = await _pump(tester);
    repository.failWith = "Couldn't delete the group. Try again.";

    await tester.drag(find.text('Weekend trip'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.pump(Motion.undo);
    await tester.pumpAndSettle();

    expect(find.text("Couldn't delete the group. Try again."), findsOneWidget);
    expect(find.text('Weekend trip'), findsOneWidget);
  });

  test('taking someone off a bill keeps everyone on their own items', () {
    const draft = SplitDraft(
      items: [
        SplitItem(name: 'Fries', cents: 600, owners: {1, 2}),
        SplitItem(name: 'Salad', cents: 900, owners: {2}),
      ],
      people: ['', 'Anna', 'Ben'],
    );
    final back = withPeople(
      draft,
      oldIds: ['me', 'anna', 'ben'],
      ids: ['me', 'ben'],
      names: ['', 'Ben'],
    );
    expect(back.people, ['', 'Ben']);
    expect(back.items.first.owners, {1});
    expect(back.items.last.owners, {1});
  });

  group('adding my share of a bill not saved yet', () {
    Future<(FakeSplitGroupRepository, FixtureFinanceRepository)> toResult(
      WidgetTester tester,
    ) async {
      final finance = FixtureFinanceRepository(demoMonth);
      final repository = await _pump(tester, finance: finance);
      await _tap(tester, find.text('Weekend trip'));
      await _tap(tester, find.text('Add a bill'));
      await _tap(tester, find.text('Type it in'));
      await _tap(tester, find.text('Split evenly'));
      await _tap(tester, find.text('Bill, with tax'));
      await tester.enterText(find.byType(TextField).last, '30.00');
      await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
      await _tap(tester, find.text('Next: who owes what'));
      return (repository, finance);
    }

    int added(FixtureFinanceRepository finance) =>
        finance.month.transactions.length - demoMonth.transactions.length;

    testWidgets('Save returns to the bill, which can still be added', (
      tester,
    ) async {
      final (repository, finance) = await toResult(tester);
      await _tap(tester, find.text(r'Add my $10.00'));
      await _tap(tester, find.widgetWithText(FilledButton, 'Save'));

      expect(added(finance), 1);
      expect(find.text('Added to Finance'), findsOneWidget);
      expect(find.text(r'Add my $10.00'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Add to Weekend trip'));
      expect(repository.groups.single.bills, hasLength(2));
    });

    testWidgets('closing after add another still counts it as added', (
      tester,
    ) async {
      final (_, finance) = await toResult(tester);
      await _tap(tester, find.text(r'Add my $10.00'));
      await _tap(tester, find.text('Save and add another'));
      await _tap(tester, find.byTooltip('Close'));

      expect(added(finance), 1);
      expect(find.text('Add to Weekend trip'), findsOneWidget);
      expect(find.text(r'Add my $10.00'), findsNothing);
      expect(find.text('Added to Finance'), findsOneWidget);
    });

    testWidgets('closing without saving keeps the button', (tester) async {
      final (_, finance) = await toResult(tester);
      await _tap(tester, find.text(r'Add my $10.00'));
      await _tap(tester, find.byTooltip('Close'));

      expect(added(finance), 0);
      expect(find.text(r'Add my $10.00'), findsOneWidget);
      expect(find.text('Added to Finance'), findsNothing);
    });
  });
}
