/// One item of the bill an entry was logged from.
class ReceiptLine {
  const ReceiptLine({required this.name, required this.cents, this.myCents});

  /// The longest name the table takes.
  static const maxName = 200;

  final String name;

  /// The printed line, before tax, tip and bill discount.
  final int cents;

  /// The user's part of it; null for an even split.
  final int? myCents;

  @override
  bool operator ==(Object other) =>
      other is ReceiptLine &&
      other.name == name &&
      other.cents == cents &&
      other.myCents == myCents;

  @override
  int get hashCode => Object.hash(name, cents, myCents);

  @override
  String toString() => 'ReceiptLine($name, $cents, $myCents)';
}
