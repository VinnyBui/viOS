import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/split/domain/group_math.dart';

void main() {
  // The Weekend trip from the approved mock.
  const trip = [
    GroupBillShares(
      paidBy: 'me',
      shares: {'anna': 2840, 'ben': 2215, 'chris': 2530, 'me': 2015},
    ),
    GroupBillShares(
      paidBy: 'ben',
      shares: {'anna': 1300, 'ben': 1300, 'me': 1300},
    ),
    GroupBillShares(
      paidBy: 'me',
      shares: {'anna': 1200, 'ben': 1200, 'chris': 1200, 'me': 1200},
    ),
    GroupBillShares(
      paidBy: 'anna',
      shares: {'anna': 2810, 'ben': 2810, 'chris': 2810, 'me': 2810},
    ),
  ];

  test('balances add up to zero', () {
    final balances = groupBalances(trip);
    expect(balances, {'me': 7075, 'anna': 3090, 'ben': -3625, 'chris': -6540});
    expect(balances.values.fold(0, (a, b) => a + b), 0);
  });

  test('settles with the fewest payments on the mock', () {
    final transfers = settleUp(groupBalances(trip));
    expect(
      [for (final t in transfers) '${t.from}>${t.to}:${t.cents}'],
      ['chris>me:6540', 'ben>anna:3090', 'ben>me:535'],
    );
  });

  test('a bill the payer has no part of still counts', () {
    final balances = groupBalances(const [
      GroupBillShares(paidBy: 'me', shares: {'anna': 500}),
    ]);
    expect(balances, {'me': 500, 'anna': -500});
  });

  test('an even group needs no payments', () {
    expect(settleUp({'me': 0, 'anna': 0}), isEmpty);
    expect(settleUp(const {}), isEmpty);
  });
}
