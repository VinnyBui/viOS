import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/split/domain/split_draft.dart';
import 'package:vi_os/features/split/domain/split_draft_json.dart';
import 'package:vi_os/features/split/domain/split_group.dart';
import 'package:vi_os/features/split/presentation/group_screen.dart';

import '../../fake_split_group_repository.dart';

void main() {
  group('draft json', () {
    test('a full draft comes back the same', () {
      const draft = SplitDraft(
        place: 'Corner Bistro',
        items: [
          SplitItem(name: 'Cheeseburger', cents: 1450, owners: {0, 2}),
          SplitItem(name: 'Fries', cents: 600, owners: {1}),
        ],
        taxCents: 164,
        tip: TipPercent(18),
        discount: DiscountAmount(200),
        people: ['', 'Anna', 'Ben'],
      );
      final back = splitDraftFromJson(draft.toJson());
      expect(back.place, 'Corner Bistro');
      expect(back.items.first.owners, {0, 2});
      expect(back.taxCents, 164);
      expect(back.tip, const TipPercent(18));
      expect(back.discount, const DiscountAmount(200));
      expect(back.people, ['', 'Anna', 'Ben']);
      expect(back.totalCents, draft.totalCents);
      expect(
        [for (final s in back.shares) s.totalCents],
        [for (final s in draft.shares) s.totalCents],
      );
    });

    test('an even draft keeps its mode, bill and tip', () {
      const draft = SplitDraft(
        mode: SplitMode.even,
        billCents: 9600,
        tip: TipAmount(500),
        people: ['', '', ''],
      );
      final back = splitDraftFromJson(draft.toJson());
      expect(back.mode, SplitMode.even);
      expect(back.billCents, 9600);
      expect(back.tip, const TipAmount(500));
      expect(back.discount, const NoDiscount());
    });

    test('an empty or odd row still opens', () {
      final back = splitDraftFromJson(const {'mode': 'nonsense', 'tip': 'x'});
      expect(back.mode, SplitMode.byItem);
      expect(back.tip, SplitDraft.defaultTip);
      expect(back.people, ['', '']);
    });
  });

  group('a group', () {
    late FakeSplitGroupRepository repo;
    late String id;

    SplitGroup current() => repo.groups.firstWhere((g) => g.id == id);

    Future<String> bill(int cents) {
      final g = current();
      return repo.saveBill(
        groupId: id,
        paidBy: g.me.id,
        place: 'Gas',
        date: DateTime(2026, 11, 1),
        shares: {for (final p in g.people) p.id: cents},
        draft: const {},
      );
    }

    setUp(() async {
      repo = FakeSplitGroupRepository();
      id = 'trip';
      await repo.createGroup(
        id,
        name: 'Weekend trip',
        people: const [
          GroupPerson(id: 'me', name: '', isMe: true),
          GroupPerson(id: 'anna', name: 'Anna'),
          GroupPerson(id: 'ben', name: 'Ben'),
        ],
      );
    });

    test('the owner comes first and owes nothing to start', () {
      expect(current().people.first.isMe, isTrue);
      expect(current().myBalanceCents, 0);
      expect(current().transfers, isEmpty);
    });

    test('a bill the owner paid is owed back', () async {
      await bill(1000);
      expect(current().billsCents, 3000);
      expect(current().myBalanceCents, 2000);
      expect(current().transfers, hasLength(2));
    });

    test('the shared text lists each payment and totals only those', () async {
      await bill(1000);
      expect(
        groupShareText(current()),
        'Weekend trip:\nAnna pays me \$10.00\nBen pays me \$10.00\nTotal \$20.00',
      );
    });

    test('the shared text speaks as the owner when they owe', () async {
      final g = current();
      await repo.saveBill(
        groupId: id,
        paidBy: g.people[1].id,
        place: 'Gas',
        date: DateTime(2026, 11, 1),
        shares: {g.me.id: 1000},
        draft: const {},
      );
      expect(
        groupShareText(current()),
        'Weekend trip:\nI pay Anna \$10.00\nTotal \$10.00',
      );
    });

    test('deleting a bill changes the totals, and Undo restores it', () async {
      final billId = await bill(1000);
      final saved = current().bills.single;
      await repo.deleteBill(billId);
      expect(current().myBalanceCents, 0);
      await repo.saveBill(
        id: saved.id,
        groupId: id,
        paidBy: saved.paidBy,
        place: saved.place,
        date: saved.date,
        shares: saved.shares,
        draft: saved.draft,
      );
      expect(current().bills.single.id, billId);
      expect(current().myBalanceCents, 2000);
    });

    test('a settled group refuses bills until it is reopened', () async {
      await repo.setSettled(id, settled: true);
      expect(current().settled, isTrue);
      await expectLater(bill(1000), throwsA(anything));
      await repo.setSettled(id, settled: false);
      await bill(1000);
      expect(current().bills, hasLength(1));
    });
  });
}
