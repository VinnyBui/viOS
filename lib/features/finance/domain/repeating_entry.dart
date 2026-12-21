/// An entry that comes back every month, waiting for a tap to be logged.
class RepeatingEntry {
  const RepeatingEntry({
    required this.id,
    required this.categoryId,
    required this.amountCents,
    required this.dayOfMonth,
    required this.startsMonth,
    this.note = '',
    this.location,
  });

  final String id;
  final String categoryId;

  /// What one tap logs; always positive.
  final int amountCents;
  final String note;
  final String? location;

  /// The day it falls due, 1 to 31.
  final int dayOfMonth;

  /// The first day of the month it was turned on from. That month already has
  /// its entry, so it's due from the month after.
  final DateTime startsMonth;

  /// The due day in [month]: the 31st is the 30th in November.
  int dueDay(DateTime month) {
    final last = DateTime(month.year, month.month + 1, 0).day;
    return dayOfMonth < last ? dayOfMonth : last;
  }
}
