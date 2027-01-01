import 'repeating_entry.dart';

/// Something to log this month: a repeating entry, or a Budget bill with a
/// due day.
class DueItem {
  const DueItem({
    required this.id,
    required this.categoryId,
    required this.amountCents,
    required this.day,
    required this.title,
    this.repeat,
  });

  /// The repeat's id, or `bill:<categoryId>`.
  final String id;
  final String categoryId;
  final int amountCents;

  /// The due day, already clamped to the month.
  final int day;
  final String title;

  /// Null for a Budget bill.
  final RepeatingEntry? repeat;
}
