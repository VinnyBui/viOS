import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/wallet_payment.dart';

WalletNotification n(String title, String text) => WalletNotification(
  id: 'x',
  package: 'com.google.android.apps.walletnfcrel',
  title: title,
  text: text,
  postedAt: DateTime(2026, 12, 16),
);

void main() {
  test('four-digit amount without a comma keeps every digit', () {
    expect(
      parseWalletNotification(n('Corner Bistro', r'$1234.56 with Visa ••1234'))
          ?.amountCents,
      123456,
    );
  });
  test('three decimals are not rounded into a wrong amount', () {
    expect(
      parseWalletNotification(n('Corner Bistro', r'$4.567 with Visa'))
          ?.amountCents,
      isNull,
    );
  });
  test('other dollar currencies are not read as USD', () {
    expect(
      parseWalletNotification(n('Corner Bistro', r'CA$12.00 with Visa')),
      isNull,
    );
  });
  test('a merchant with "Rewards" in its name is still logged', () {
    expect(
      parseWalletNotification(n('Rewards Cafe', r'$4.50 with Visa'))
          ?.amountCents,
      450,
    );
  });
  test('US dollars and plain dollar amounts still parse', () {
    expect(
      parseWalletNotification(n('Corner Bistro', r'US$12 with Visa'))
          ?.amountCents,
      1200,
    );
    expect(
      parseWalletNotification(n('Corner Bistro', r'A$5 with Visa')),
      isNull,
    );
  });
  test('a declined body still drops the payment, whatever the title', () {
    expect(
      parseWalletNotification(
        n('Samsung Wallet', r'Payment of $4.50 declined'),
      ),
      isNull,
    );
    expect(
      parseWalletNotification(n('Rewards Cafe', r'$4.50 payment declined')),
      isNull,
    );
  });
}
