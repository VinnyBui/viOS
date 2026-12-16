import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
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
  final learned = <String, String>{};
  bool offline = false;

  @override
  Future<String?> categoryAt(String merchant) async =>
      learned[merchant.toLowerCase()];

  @override
  Future<bool> add(WalletPayment payment, {required String categoryId}) async {
    if (offline) throw const FinanceFailure('offline');
    if (added.any((a) => a.$1.key == payment.key)) return false;
    added.add((payment, categoryId));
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
    expect(await importer.run(), 1);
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
    expect(await importer.run(), 0);
    expect(payments.added, hasLength(1));
    expect(inbox.items, isEmpty);
  });

  test('offline keeps the purchase for next time', () async {
    payments.offline = true;
    expect(await importer.run(), 0);
    expect(inbox.items.map((n) => n.id), contains('1'));
  });

  test('no budget yet keeps the purchase for next time', () async {
    importer = build(emptyMonth);
    expect(await importer.run(), 0);
    expect(inbox.items.map((n) => n.id), ['1']);
  });
}
