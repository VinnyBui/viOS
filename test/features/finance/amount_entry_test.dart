import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/amount_entry.dart';

AmountEntry _type(String keys) =>
    keys.split('').fold(const AmountEntry(), (e, k) => e.press(k));

void main() {
  test('cents from whole, partial and full decimals', () {
    expect(_type('18').cents, 1800);
    expect(_type('18.').cents, 1800);
    expect(_type('18.4').cents, 1840);
    expect(_type('18.40').cents, 1840);
    expect(_type('.5').cents, 50);
    expect(const AmountEntry().cents, 0);
  });

  test('ignores a second point and a third decimal', () {
    expect(_type('1.2.3').text, '1.23');
    expect(_type('1.234').text, '1.23');
  });

  test('a point first becomes 0.', () {
    expect(_type('.').text, '0.');
    expect(_type('.').backspace().text, '');
  });

  test('no leading zeros', () {
    expect(_type('005').text, '5');
    expect(_type('0.05').cents, 5);
  });

  test('stops at the cap', () {
    expect(_type('99999.99').cents, AmountEntry.maxCents);
    expect(_type('999999').text, '99999');
    expect(_type('99999.999').text, '99999.99');
  });

  test('backspace removes the last key', () {
    expect(_type('18.4').backspace().text, '18.');
    expect(const AmountEntry().backspace().text, '');
  });

  test('display groups thousands and keeps what was typed', () {
    expect(_type('1234.5').display, '1,234.5');
    expect(_type('99999').display, '99,999');
    expect(const AmountEntry().display, '0');
  });
}
