import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/domain/merchant_name.dart';
import 'package:vi_os/features/finance/domain/wallet_import.dart';
import 'package:vi_os/features/finance/domain/wallet_payment.dart';

import '../../../dev/finance_fixtures.dart';

class _Inbox implements WalletInbox {
  _Inbox(this.items);

  final List<WalletNotification> items;

  @override
  Future<List<WalletNotification>> pending() async => [...items];

  @override
  Future<void> remove(List<String> ids) async =>
      items.removeWhere((n) => ids.contains(n.id));
}

class _Payments implements WalletPaymentRepository {
  final added = <(WalletPayment, String)>[];
  final guesses = <bool>[];
  final learned = <String, String>{};
  final known = <KnownMerchant>[];
  final asked = <String>[];
  int knownLoads = 0;
  bool offline = false;

  @override
  Future<String?> categoryAt(String merchant) async {
    asked.add(merchant);
    return learned[merchant.toLowerCase()];
  }

  @override
  Future<List<KnownMerchant>> knownMerchants() async {
    if (offline) throw const FinanceFailure('offline');
    knownLoads++;
    return [...known];
  }

  @override
  Future<bool> add(
    WalletPayment payment, {
    required String categoryId,
    bool guessed = false,
  }) async {
    if (offline) throw const FinanceFailure('offline');
    if (added.any((a) => a.$1.key == payment.key)) return false;
    added.add((payment, categoryId));
    guesses.add(guessed);
    return true;
  }
}

WalletNotification _n(String id, String title, String text) =>
    WalletNotification(
      id: id,
      package: 'com.google.android.apps.walletnfcrel',
      title: title,
      text: text,
      postedAt: DateTime(2026, 10, 20, 12),
    );

void main() {
  late _Inbox inbox;
  late _Payments payments;
  late WalletImporter importer;

  WalletImporter build(FinanceMonth month) => WalletImporter(
    inbox: inbox,
    payments: payments,
    finance: FixtureFinanceRepository(month),
    today: () => DateTime(2026, 10, 25),
  );

  setUp(() {
    payments = _Payments();
    inbox = _Inbox([
      _n('1', 'Blue Bottle', r'$4.50 with Visa'),
      _n('2', 'Google Wallet', 'Your card is ready'),
    ]);
    importer = build(demoMonth);
  });

  test('logs purchases, drops the rest, empties the inbox', () async {
    expect((await importer.run()).added, 1);
    expect(payments.added.single.$1.amountCents, 450);
    expect(inbox.items, isEmpty);
  });

  test('files a merchant where it was last filed', () async {
    final eatOut = demoMonth.expenses.last.id;
    payments.learned['blue bottle'] = eatOut;
    await importer.run();
    expect(payments.added.single.$2, eatOut);
  });

  test('a learned category no longer in the plan falls back', () async {
    payments.learned['blue bottle'] = 'gone';
    await importer.run();
    final misc = demoMonth.expenses.where((c) => c.icon == CategoryIcon.misc);
    expect(
      payments.added.single.$2,
      misc.firstOrNull?.id ?? demoMonth.expenses.first.id,
    );
  });

  test('a repost of the same payment is logged once', () async {
    await importer.run();
    inbox.items.add(_n('1', 'Blue Bottle', r'$4.50 with Visa'));
    expect((await importer.run()).added, 0);
    expect(payments.added, hasLength(1));
    expect(inbox.items, isEmpty);
  });

  test('offline keeps the purchase for next time', () async {
    payments.offline = true;
    expect((await importer.run()).added, 0);
    expect(inbox.items.map((n) => n.id), contains('1'));
  });

  test('no budget yet keeps the purchase for next time', () async {
    importer = build(emptyMonth);
    expect((await importer.run()).added, 0);
    expect(inbox.items.map((n) => n.id), ['1']);
  });

  test('a fallback category is marked guessed, a learned one is not', () async {
    await importer.run();
    expect(payments.guesses, [true]);

    inbox.items.add(_n('3', 'Blue Bottle', r'$5.00 with Visa'));
    payments.learned['blue bottle'] = demoMonth.expenses.last.id;
    await importer.run();
    expect(payments.guesses, [true, false]);
  });

  test('counts what it added per wallet', () async {
    inbox.items.add(
      WalletNotification(
        id: '3',
        package: 'com.samsung.android.spay',
        title: 'Samsung Wallet',
        text: r'You paid $3.00 at Deli',
        postedAt: DateTime(2026, 10, 21),
      ),
    );
    final result = await importer.run();
    expect(result.byWallet, {Wallet.google: 1, Wallet.samsung: 1});
    expect(result.added, 2);
  });

  test('drops payments older than 60 days without logging them', () async {
    inbox.items.add(
      WalletNotification(
        id: 'old',
        package: 'com.google.android.apps.walletnfcrel',
        title: 'Old Place',
        text: r'$9.00 with Visa',
        postedAt: DateTime(2026, 8, 20),
      ),
    );
    final result = await importer.run();
    expect(result.added, 1);
    expect(payments.added.map((a) => a.$1.merchant), ['Blue Bottle']);
    expect(inbox.items, isEmpty);
  });

  test('a payment exactly 60 days old is still logged', () async {
    inbox.items.add(
      WalletNotification(
        id: 'edge',
        package: 'com.google.android.apps.walletnfcrel',
        title: 'Edge Place',
        text: r'$9.00 with Visa',
        postedAt: DateTime(2026, 8, 26, 9),
      ),
    );
    await importer.run();
    expect(payments.added.map((a) => a.$1.merchant), contains('Edge Place'));
  });

  test('saves a raw name as the user already types it', () async {
    final eatOut = demoMonth.expenses.last.id;
    payments.known.add((location: 'Seven Leaves', fromWallet: false));
    payments.learned['seven leaves'] = eatOut;
    inbox.items
      ..clear()
      ..add(_n('4', 'SQ *CH-SEVEN LEAVES CAFE', r'$6.25 with Visa'));
    await importer.run();
    final (payment, category) = payments.added.single;
    expect(payment.merchant, 'Seven Leaves');
    expect(payment.key, 'google:4');
    expect(category, eatOut);
    expect(payments.asked, ['Seven Leaves']);
    expect(payments.guesses, [false]);
  });

  test('a digit in the wallet matches the number typed as a word', () async {
    payments.known.add((location: 'Seven Leaves', fromWallet: false));
    inbox.items
      ..clear()
      ..add(_n('4', 'SQ *CH-7 LEAVES CAFE', r'$6.25 with Visa'));
    await importer.run();
    expect(payments.added.single.$1.merchant, 'Seven Leaves');
  });

  test('still learns from an entry saved under the raw name', () async {
    final eatOut = demoMonth.expenses.last.id;
    payments.learned['tst* night owl'] = eatOut;
    inbox.items
      ..clear()
      ..add(_n('4', 'TST* NIGHT OWL', r'$6.25 with Visa'));
    await importer.run();
    expect(payments.added.single.$1.merchant, 'Night Owl');
    expect(payments.added.single.$2, eatOut);
  });

  test('a new place is saved cleaned', () async {
    inbox.items
      ..clear()
      ..add(_n('4', 'TST* NIGHT OWL #12', r'$6.25 with Visa'));
    await importer.run();
    expect(payments.added.single.$1.merchant, 'Night Owl');
  });

  test('loads known names once per run', () async {
    inbox.items.add(_n('3', 'Deli', r'$5.00 with Visa'));
    await importer.run();
    expect(payments.knownLoads, 1);
  });
}
