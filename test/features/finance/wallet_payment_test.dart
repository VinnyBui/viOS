import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/wallet_payment.dart';

const _google = 'com.google.android.apps.walletnfcrel';
const _samsung = 'com.samsung.android.spay';

WalletNotification _n(
  String title,
  String text, {
  String package = _google,
  String bigText = '',
}) => WalletNotification(
  id: 'abc',
  package: package,
  title: title,
  text: text,
  bigText: bigText,
  postedAt: DateTime(2026, 12, 15, 23, 59),
);

void main() {
  test('Wallet.fromKey reads the prefix', () {
    expect(Wallet.fromKey('google:abc'), Wallet.google);
    expect(Wallet.fromKey('samsung:abc'), Wallet.samsung);
    expect(Wallet.fromKey('other:abc'), isNull);
    expect(Wallet.fromKey(null), isNull);
  });

  test('Google Wallet: merchant in the title, amount in the text', () {
    final p = parseWalletNotification(
      _n('Blue Bottle Coffee', r'$4.50 with Visa •••• 1234'),
    )!;
    expect(p.amountCents, 450);
    expect(p.merchant, 'Blue Bottle Coffee');
    expect(p.wallet, Wallet.google);
    expect(p.date, DateTime(2026, 12, 15));
    expect(p.key, 'google:abc');
  });

  test('thousands and whole dollars', () {
    expect(
      parseWalletNotification(_n('Costco', r'$1,234.5 with Mastercard'))!
          .amountCents,
      123450,
    );
    expect(parseWalletNotification(_n('Bart', r'$20'))!.amountCents, 2000);
  });

  test('Samsung Wallet: "… at merchant" when the title is the wallet', () {
    final p = parseWalletNotification(
      _n(
        'Samsung Wallet',
        "You paid \$12.34 at Trader Joe's with Visa ••5678.",
        package: _samsung,
      ),
    )!;
    expect(p.amountCents, 1234);
    expect(p.merchant, "Trader Joe's");
    expect(p.wallet, Wallet.samsung);
  });

  test('amount in the title, merchant in the text', () {
    final p = parseWalletNotification(_n(r'$8.00 paid', 'at Shell 0423'))!;
    expect(p.amountCents, 800);
    expect(p.merchant, 'Shell 0423');
  });

  test('no merchant found leaves it null', () {
    final p = parseWalletNotification(_n('Payment', r'$3.10 with Visa'))!;
    expect(p.merchant, isNull);
  });

  test('prefers the expanded text', () {
    final p = parseWalletNotification(
      _n('Target', r'$5.00…', bigText: r'$52.99 with Visa •••• 1234'),
    )!;
    expect(p.amountCents, 5299);
  });

  test('skips what is not a purchase', () {
    for (final (title, text) in [
      ('Blue Bottle', r'Payment declined: $4.50'),
      ('Amazon', r'Refund of $20.00 to Visa'),
      ('Google Wallet', 'Your card is ready to use'),
      ('Samsung Wallet', r'You earned $0.50 cash back'),
      ('Google Wallet', r'Alex sent you $10.00'),
    ]) {
      expect(parseWalletNotification(_n(title, text)), isNull, reason: text);
    }
  });

  test('skips other apps', () {
    expect(
      parseWalletNotification(
        _n('Blue Bottle', r'$4.50', package: 'com.venmo'),
      ),
      isNull,
    );
  });

  test('caps a long merchant at the column limit', () {
    final p = parseWalletNotification(_n('A' * 150, r'$1.00'))!;
    expect(p.merchant!.length, 100);
  });

  test('fromJson reads what the listener stores', () {
    final n = WalletNotification.fromJson({
      'id': 'x',
      'package': _google,
      'title': 'T',
      'text': r'$1',
      'bigText': '',
      'postedAt': DateTime(2026, 1, 2).millisecondsSinceEpoch,
    })!;
    expect(n.postedAt, DateTime(2026, 1, 2));
    expect(WalletNotification.fromJson({'id': 1}), isNull);
  });
}
