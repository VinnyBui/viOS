import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/split/domain/receipt.dart';
import 'package:vi_os/features/split/domain/split_draft.dart';
import 'package:vi_os/features/split/domain/split_math.dart';

int _sum(Iterable<int> xs) => xs.fold(0, (a, b) => a + b);

void main() {
  group('allocate', () {
    test('hands out every cent, leftovers to the largest remainders', () {
      expect(allocate(100, [1, 1, 1]), [34, 33, 33]);
      expect(allocate(800, [2458, 2650, 2088, 1945]), [215, 232, 183, 170]);
      expect(_sum(allocate(800, [2458, 2650, 2088, 1945])), 800);
    });

    test('with no weight it splits evenly', () {
      expect(allocate(10, [0, 0, 0]), [4, 3, 3]);
    });

    test('nothing to hand out is all zeros', () {
      expect(allocate(0, [5, 1]), [0, 0]);
    });
  });

  group('splitEven', () {
    test('the owner covers the odd cents', () {
      expect(splitEven(11729, 4), [2933, 2932, 2932, 2932]);
      expect(splitEven(100, 3), [34, 33, 33]);
      expect(splitEven(1000, 4), [250, 250, 250, 250]);
    });

    test('always adds up to the bill', () {
      for (final (total, n) in [(1, 5), (99999, 7), (12345, 30)]) {
        final shares = splitEven(total, n);
        expect(shares, hasLength(n));
        expect(_sum(shares), total);
      }
    });
  });

  group('splitByItem', () {
    // The Corner Bistro bill from the mocks.
    const items = [1695, 1550, 1425, 1395, 850, 1100, 675, 450];
    const owners = [
      {0},
      {1},
      {2},
      {3},
      {0, 1, 2, 3},
      {0, 1},
      {1, 3},
      {2},
    ];

    test('items split between owners, tax by share, tip evenly', () {
      final shares = splitByItem(
        itemCents: items,
        owners: owners,
        people: 4,
        taxCents: 800,
        tipCents: 1645,
      );
      expect([for (final s in shares) s.itemsCents], [2458, 2651, 2087, 1944]);
      expect(_sum([for (final s in shares) s.itemsCents]), 9140);
      expect(_sum([for (final s in shares) s.taxCents]), 800);
      expect([for (final s in shares) s.tipCents], [412, 411, 411, 411]);
      expect(_sum([for (final s in shares) s.totalCents]), 11585);
      // More items means more tax.
      expect(shares[1].taxCents, greaterThan(shares[3].taxCents));
    });

    test('unassigned items and their tax wait until someone has them', () {
      final partial = [...owners]..[7] = <int>{};
      final shares = splitByItem(
        itemCents: items,
        owners: partial,
        people: 4,
        taxCents: 800,
        tipCents: 1645,
      );
      final total = _sum([for (final s in shares) s.totalCents]);
      expect(total, lessThan(11585));
      expect(shares[2].itemsCents, 2087 - 450);
    });

    test('a bill discount comes off by share and adds up exactly', () {
      final shares = splitByItem(
        itemCents: items,
        owners: owners,
        people: 4,
        taxCents: 800,
        tipCents: 1645,
        discountCents: 1001,
      );
      expect(_sum([for (final s in shares) s.discountCents]), 1001);
      expect(_sum([for (final s in shares) s.totalCents]), 11585 - 1001);
      expect(shares[1].discountCents, greaterThan(shares[3].discountCents));
    });

    test('an unassigned item keeps its part of the discount back', () {
      final partial = [...owners]..[7] = <int>{};
      final shares = splitByItem(
        itemCents: items,
        owners: partial,
        people: 4,
        taxCents: 0,
        tipCents: 0,
        discountCents: 914,
      );
      // 4.50 of 91.40 is waiting, and so is its 0.45 of the discount.
      expect(_sum([for (final s in shares) s.discountCents]), 914 - 45);
    });

    test('a penny shared three ways still adds up', () {
      final shares = splitByItem(
        itemCents: const [1],
        owners: const [
          {0, 1, 2},
        ],
        people: 3,
        taxCents: 0,
        tipCents: 0,
      );
      expect(_sum([for (final s in shares) s.totalCents]), 1);
    });

    test('with nothing bought, tax splits evenly', () {
      final shares = splitByItem(
        itemCents: const [],
        owners: const [],
        people: 2,
        taxCents: 3,
        tipCents: 0,
      );
      expect([for (final s in shares) s.taxCents], [2, 1]);
    });
  });

  group('uniqueInitials', () {
    test('as short as tells people apart', () {
      expect(uniqueInitials(['', 'Anna', 'Alex', 'Ben']), [
        'Me',
        'An',
        'Al',
        'B',
      ]);
    });

    test('blank names show their place', () {
      expect(uniqueInitials(['', '', 'Christopher-Alexander', '']), [
        'Me',
        '2',
        'C',
        '4',
      ]);
    });

    test('up to three letters before falling back', () {
      expect(uniqueInitials(['', 'Vicent T', 'Veronica T']), [
        'Me',
        'Vi',
        'Ve',
      ]);
      expect(uniqueInitials(['', 'Dan', 'Dave']), ['Me', 'Dan', 'Dav']);
    });

    test('first letter of each word when three letters match', () {
      expect(uniqueInitials(['', 'Vic T', 'Vic B']), ['Me', 'VT', 'VB']);
      expect(uniqueInitials(['', 'Vic', 'Vic B']), ['Me', 'V', 'VB']);
    });

    test('names that share three letters fall back to letter and place', () {
      expect(uniqueInitials(['', 'Chris', 'Christine']), ['Me', 'C2', 'C3']);
      expect(uniqueInitials(['', 'Sam', 'Sam']), ['Me', 'S2', 'S3']);
      expect(uniqueInitials(['', 'Vicent T', 'Vicky T']), ['Me', 'V2', 'V3']);
    });

    test('labels that land on the same letters fall back too', () {
      expect(uniqueInitials(['', 'Vtor', 'Vic T', 'Vic B']), [
        'Me',
        'V2',
        'V3',
        'VB',
      ]);
    });
  });

  group('SplitDraft', () {
    test('a scan fills in the bill, keeping what was typed', () {
      const receipt = Receipt(
        merchant: 'Corner Bistro',
        items: [ReceiptItem(name: 'Fries', cents: 850)],
        taxCents: 70,
        totalCents: 920,
      );
      final draft = const SplitDraft(place: 'Mine').withReceipt(receipt);
      expect(draft.place, 'Mine');
      expect(draft.items.single.name, 'Fries');
      expect(draft.taxCents, 70);
      expect(draft.billCents, 920);
      expect(draft.tip, SplitDraft.defaultTip);
    });

    test('a tip printed on the receipt is kept, not added again', () {
      const receipt = Receipt(
        items: [ReceiptItem(name: 'Pizza', cents: 2000)],
        tipCents: 400,
        totalCents: 2400,
      );
      final draft = const SplitDraft(mode: SplitMode.even).withReceipt(receipt);
      expect(draft.tip, const TipAmount(400));
      expect(draft.billCents, 2000);
      expect(draft.totalCents, 2400);
    });

    test('the tip percentage comes off the subtotal, or the bill', () {
      const items = [SplitItem(name: 'A', cents: 10000)];
      const tip = TipPercent(18);
      expect(
        const SplitDraft(items: items, taxCents: 900, tip: tip).tipCents,
        1800,
      );
      expect(
        const SplitDraft(
          mode: SplitMode.even,
          billCents: 9940,
          tip: tip,
        ).tipCents,
        1789,
      );
      // No tip until one is picked.
      expect(const SplitDraft(items: items).tipCents, 0);
    });

    test('a bill discount comes off the total, but not the tip base', () {
      const items = [SplitItem(name: 'A', cents: 10000)];
      const draft = SplitDraft(
        items: items,
        taxCents: 900,
        tip: TipPercent(18),
        discount: DiscountPercent(20),
      );
      expect(draft.discountCents, 2000);
      expect(draft.tipCents, 1800);
      expect(draft.beforeTipCents, 8900);
      expect(draft.totalCents, 10700);
      expect(_sum([for (final s in draft.shares) s.discountCents]), 0);
    });

    test("a discount can't come to more than the items", () {
      const draft = SplitDraft(
        items: [SplitItem(name: 'A', cents: 500)],
        discount: DiscountAmount(900),
      );
      expect(draft.discountCents, 500);
      expect(draft.totalCents, 0);
    });

    test('an even split ignores a bill discount', () {
      const draft = SplitDraft(
        mode: SplitMode.even,
        billCents: 5000,
        discount: DiscountAmount(900),
      );
      expect(draft.discountCents, 0);
      expect(draft.totalCents, 5000);
    });

    test("a scanned bill discount fills the line, unless one's set", () {
      const receipt = Receipt(
        items: [ReceiptItem(name: 'Pasta', cents: 2000)],
        billDiscountCents: 300,
        totalCents: 1700,
      );
      final draft = const SplitDraft().withReceipt(receipt);
      expect(draft.discount, const DiscountAmount(300));
      expect(draft.beforeTipCents, 1700);
      expect(
        const SplitDraft(discount: DiscountPercent(10))
            .withReceipt(receipt)
            .discount,
        const DiscountPercent(10),
      );
    });
  });

  group('Receipt.fromJson', () {
    test('drops anything malformed', () {
      final r = Receipt.fromJson({
        'merchant': '  ',
        'items': [
          {'name': 'Good', 'price_cents': 500},
          {'name': '', 'price_cents': 100},
          {'name': 'Negative', 'price_cents': -5},
          {'name': 'Float', 'price_cents': 1.5},
          'not a map',
        ],
        'tax_cents': 'ten',
        'tip_cents': null,
        'total_cents': 99999999,
        'bill_discount_cents': 250,
      });
      expect(r.billDiscountCents, 250);
      expect(r.merchant, isNull);
      expect(r.items.single.name, 'Good');
      expect(r.taxCents, 0);
      expect(r.tipCents, isNull);
      expect(r.totalCents, isNull);
    });
  });
}
