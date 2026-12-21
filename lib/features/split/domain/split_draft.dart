import '../../finance/domain/receipt_line.dart';
import 'receipt.dart';
import 'split_math.dart';

enum SplitMode { byItem, even }

/// How the tip is set: a percentage of the subtotal (or of the bill, when
/// splitting evenly), a dollar amount, or none.
sealed class Tip {
  const Tip();
}

final class TipPercent extends Tip {
  const TipPercent(this.percent);
  final int percent;

  @override
  bool operator ==(Object other) =>
      other is TipPercent && other.percent == percent;
  @override
  int get hashCode => percent.hashCode;
}

final class TipAmount extends Tip {
  const TipAmount(this.cents);
  final int cents;

  @override
  bool operator ==(Object other) => other is TipAmount && other.cents == cents;
  @override
  int get hashCode => cents.hashCode;
}

final class NoTip extends Tip {
  const NoTip();

  @override
  bool operator ==(Object other) => other is NoTip;
  @override
  int get hashCode => 0;
}

/// Money off the whole bill: a percentage of the subtotal, a dollar
/// amount, or none. Only itemised bills have one; an even split starts
/// from what was actually paid.
sealed class Discount {
  const Discount();
}

final class DiscountPercent extends Discount {
  const DiscountPercent(this.percent);
  final int percent;

  @override
  bool operator ==(Object other) =>
      other is DiscountPercent && other.percent == percent;
  @override
  int get hashCode => percent.hashCode;
}

final class DiscountAmount extends Discount {
  const DiscountAmount(this.cents);
  final int cents;

  @override
  bool operator ==(Object other) =>
      other is DiscountAmount && other.cents == cents;
  @override
  int get hashCode => cents.hashCode;
}

final class NoDiscount extends Discount {
  const NoDiscount();

  @override
  bool operator ==(Object other) => other is NoDiscount;
  @override
  int get hashCode => 0;
}

/// Where the receipt read stands. Typed bills never scan.
sealed class ScanState {
  const ScanState();
}

final class NotScanned extends ScanState {
  const NotScanned();
}

final class Reading extends ScanState {
  const Reading();
}

final class Read extends ScanState {
  const Read(this.receipt);
  final Receipt receipt;
}

final class ScanFailed extends ScanState {
  const ScanFailed(this.message);
  final String message;
}

class SplitItem {
  const SplitItem({
    required this.name,
    required this.cents,
    this.owners = const {},
  });

  final String name;
  final int cents;

  /// Indexes into [SplitDraft.people] of who had it.
  final Set<int> owners;

  SplitItem copyWith({String? name, int? cents, Set<int>? owners}) => SplitItem(
    name: name ?? this.name,
    cents: cents ?? this.cents,
    owners: owners ?? this.owners,
  );
}

/// One bill being split. Nothing here is saved; it lives until the next
/// split starts.
class SplitDraft {
  const SplitDraft({
    this.mode = SplitMode.byItem,
    this.scan = const NotScanned(),
    this.place = '',
    this.items = const [],
    this.taxCents = 0,
    this.tip = defaultTip,
    this.discount = const NoDiscount(),
    this.people = const ['', ''],
    this.billCents = 0,
  });

  static const defaultTip = NoTip();
  static const maxPeople = 30;

  final SplitMode mode;
  final ScanState scan;
  final String place;
  final List<SplitItem> items;
  final int taxCents;
  final Tip tip;
  final Discount discount;

  /// Everyone splitting, the owner first. Blank names are fine: they read
  /// as Person 2, Person 3 and so on. The owner's entry is ignored.
  final List<String> people;

  /// Evenly: the bill before the tip, tax included.
  final int billCents;

  int get subtotalCents => items.fold(0, (a, i) => a + i.cents);

  /// Never more than the items come to.
  int get discountCents {
    if (mode == SplitMode.even) return 0;
    final cents = switch (discount) {
      DiscountPercent(:final percent) => tipAt(subtotalCents, percent),
      DiscountAmount(:final cents) => cents,
      NoDiscount() => 0,
    };
    return cents.clamp(0, subtotalCents);
  }

  /// What the tip's percentage is taken from: the bill before any
  /// discount, as tips usually are.
  int get tipBaseCents => mode == SplitMode.even ? billCents : subtotalCents;

  int get tipCents => switch (tip) {
    TipPercent(:final percent) => tipAt(tipBaseCents, percent),
    TipAmount(:final cents) => cents,
    NoTip() => 0,
  };

  int get totalCents =>
      mode == SplitMode.even ? billCents + tipCents : beforeTipCents + tipCents;

  /// Items less the discount, plus tax: to check against what the receipt
  /// printed.
  int get beforeTipCents => subtotalCents - discountCents + taxCents;

  String nameOf(int person) => person == 0
      ? 'Me'
      : people[person].trim().isEmpty
      ? 'Person ${person + 1}'
      : people[person].trim();

  List<String> get names => [for (var i = 0; i < people.length; i++) nameOf(i)];

  List<String> get initials => uniqueInitials(people);

  List<int> get unassigned => [
    for (var i = 0; i < items.length; i++)
      if (items[i].owners.isEmpty) i,
  ];

  List<Share> get shares => splitByItem(
    itemCents: [for (final i in items) i.cents],
    owners: [for (final i in items) i.owners],
    people: people.length,
    taxCents: taxCents,
    tipCents: tipCents,
    discountCents: discountCents,
  );

  List<int> get evenShares => splitEven(totalCents, people.length);

  /// The items as saved with the owner's entry: their part of each, as the
  /// result screen shows it, and nobody else's.
  List<ReceiptLine> get receiptLines => [
    for (final item in items)
      ReceiptLine(
        name: item.name.length > ReceiptLine.maxName
            ? item.name.substring(0, ReceiptLine.maxName)
            : item.name,
        cents: item.cents,
        myCents: mode == SplitMode.even
            ? null
            : item.owners.contains(0)
            ? (item.cents / item.owners.length).round()
            : 0,
      ),
  ];

  SplitDraft copyWith({
    SplitMode? mode,
    ScanState? scan,
    String? place,
    List<SplitItem>? items,
    int? taxCents,
    Tip? tip,
    Discount? discount,
    List<String>? people,
    int? billCents,
  }) => SplitDraft(
    mode: mode ?? this.mode,
    scan: scan ?? this.scan,
    place: place ?? this.place,
    items: items ?? this.items,
    taxCents: taxCents ?? this.taxCents,
    tip: tip ?? this.tip,
    discount: discount ?? this.discount,
    people: people ?? this.people,
    billCents: billCents ?? this.billCents,
  );

  /// Fills in what the receipt says, keeping anything already typed.
  SplitDraft withReceipt(Receipt r) {
    final tip = r.tipCents;
    final printed = r.totalCents;
    final read =
        r.items.fold(0, (a, i) => a + i.cents) -
        r.billDiscountCents +
        r.taxCents;
    final bill = printed != null ? printed - (tip ?? 0) : read;
    return copyWith(
      scan: Read(r),
      place: place.isEmpty ? r.merchant ?? '' : place,
      items: items.isEmpty
          ? [for (final i in r.items) SplitItem(name: i.name, cents: i.cents)]
          : items,
      taxCents: taxCents == 0 ? r.taxCents : taxCents,
      // A tip printed on the receipt was already added to the bill.
      tip: tip != null && tip > 0 ? TipAmount(tip) : this.tip,
      discount: discount is NoDiscount && r.billDiscountCents > 0
          ? DiscountAmount(r.billDiscountCents)
          : discount,
      billCents: billCents == 0 && bill > 0 ? bill : billCents,
    );
  }
}
