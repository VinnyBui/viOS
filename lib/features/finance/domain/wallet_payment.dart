/// A notification a wallet app posted, as the phone kept it.
class WalletNotification {
  const WalletNotification({
    required this.id,
    required this.package,
    required this.title,
    required this.text,
    required this.postedAt,
    this.bigText = '',
  });

  /// Stable across reposts of the same notification.
  final String id;
  final String package;
  final String title;
  final String text;
  final String bigText;
  final DateTime postedAt;

  static WalletNotification? fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final package = json['package'];
    final postedAt = json['postedAt'];
    if (id is! String || package is! String || postedAt is! num) return null;
    return WalletNotification(
      id: id,
      package: package,
      title: json['title'] as String? ?? '',
      text: json['text'] as String? ?? '',
      bigText: json['bigText'] as String? ?? '',
      postedAt: DateTime.fromMillisecondsSinceEpoch(postedAt.toInt()),
    );
  }
}

enum Wallet {
  google('com.google.android.apps.walletnfcrel', 'Google Wallet'),
  samsung('com.samsung.android.spay', 'Samsung Wallet');

  const Wallet(this.package, this.label);

  final String package;
  final String label;

  static Wallet? fromPackage(String package) =>
      values.where((w) => w.package == package).firstOrNull;

  /// The wallet a `transactions.wallet_key` ("google:…", "samsung:…") names.
  static Wallet? fromKey(String? key) {
    if (key == null) return null;
    return values.where((w) => key.startsWith('${w.name}:')).firstOrNull;
  }
}

/// A purchase read off a wallet notification.
class WalletPayment {
  const WalletPayment({
    required this.key,
    required this.wallet,
    required this.amountCents,
    required this.merchant,
    required this.date,
  });

  /// Which notification it came from, so it's only ever logged once.
  final String key;
  final Wallet wallet;
  final int amountCents;

  /// Where it was spent, or null when the notification doesn't say.
  final String? merchant;
  final DateTime date;

  WalletPayment withMerchant(String? name) => WalletPayment(
    key: key,
    wallet: wallet,
    amountCents: amountCents,
    merchant: name,
    date: date,
  );
}

// $4.50, $ 1,234.56, US$12, €3,50 is left alone (no dollars in viOS yet).
// "CA$12" and "A$5" are other dollars, so a letter may not precede the sign;
// "$4.567" and "$12.345,00" are rejected rather than rounded.
final _amount = RegExp(
  r'(?<![A-Za-z])(?:US)?\$\s?(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{1,2}))?(?!\d|\.\d)',
);

// Notifications that mention money but aren't a purchase that went through.
// Matched against the body only, so a merchant called "Rewards Cafe" still
// counts; wallets that title the notification with their own name put
// "declined" and the like in the body.
final _notAPurchase = RegExp(
  r'\b(?:declined|failed|unsuccessful|couldn.t|could not|refund(?:ed)?|'
  r'returned|cash ?back|rewards?|points?|offers?|balance|added to|'
  r'transfer(?:red)?|received|sent you|requested)\b',
  caseSensitive: false,
);

// "at Blue Bottle", "to Blue Bottle"; stops before " with Visa ••1234".
final _merchantAfter = RegExp(
  r'\b(?:at|to)\s+(.+?)(?:\s+(?:with|using|on)\s+.*)?[.!]?$',
  caseSensitive: false,
);

/// The purchase in [n], or null when it isn't one: no dollar amount, a
/// wallet this doesn't know, or a decline, refund, offer and the like.
WalletPayment? parseWalletNotification(WalletNotification n) {
  final wallet = Wallet.fromPackage(n.package);
  if (wallet == null) return null;

  final title = _clean(n.title);
  final body = _clean(n.bigText.isNotEmpty ? n.bigText : n.text);
  if (_notAPurchase.hasMatch(body)) return null;

  final match = _amount.firstMatch(body) ?? _amount.firstMatch(title);
  if (match == null) return null;
  final whole = int.parse(match[1]!.replaceAll(',', ''));
  final cents = int.parse((match[2] ?? '').padRight(2, '0'));
  final amount = whole * 100 + cents;
  if (amount <= 0 || whole > 99999) return null;

  return WalletPayment(
    key: '${wallet.name}:${n.id}',
    wallet: wallet,
    amountCents: amount,
    merchant: _merchant(title, body, wallet),
    date: DateTime(n.postedAt.year, n.postedAt.month, n.postedAt.day),
  );
}

/// Google Wallet puts the merchant in the title ("Blue Bottle Coffee",
/// "$4.50 with Visa ••1234"). Otherwise look for "at …" in the text.
String? _merchant(String title, String body, Wallet wallet) {
  final titleIsPlace =
      title.isNotEmpty &&
      !_amount.hasMatch(title) &&
      !_isWalletName(title, wallet);
  if (titleIsPlace) return _cap(title);

  for (final text in [body, title]) {
    final rest = text.substring(_amount.firstMatch(text)?.end ?? 0);
    final after = _merchantAfter.firstMatch(rest.trim());
    final place = after?[1]?.trim();
    if (place != null && place.isNotEmpty && !_amount.hasMatch(place)) {
      return _cap(place);
    }
  }
  return null;
}

bool _isWalletName(String title, Wallet wallet) {
  final t = title.toLowerCase();
  return t == wallet.label.toLowerCase() ||
      t.contains('google pay') ||
      t.contains('samsung pay') ||
      t.contains('wallet') ||
      t.contains('payment') ||
      t.contains('purchase') ||
      t.contains('transaction');
}

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

// transactions.location holds at most 100 characters.
String _cap(String s) => s.length <= 100 ? s : s.substring(0, 100).trimRight();
