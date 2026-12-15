import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', //
  'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "Nov 17th, 2026".
String fullDate(DateTime d) =>
    '${_months[d.month - 1]} ${ordinal(d.day)}, ${d.year}';

String ordinal(int day) {
  if (day >= 11 && day <= 13) return '${day}th';
  return switch (day % 10) {
    1 => '${day}st',
    2 => '${day}nd',
    3 => '${day}rd',
    _ => '${day}th',
  };
}

/// Today's date, top right of a module's screens.
class DatePill extends StatelessWidget {
  const DatePill({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: NightColors.card,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Text(
        fullDate(date),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// A module's title on the left and today's date (or the module's own
/// [pill]) on the right, always on one row. If the pill is tight its text
/// wraps inside it rather than dropping below the title; at very large text
/// it stacks instead.
class DateHeader extends StatelessWidget {
  const DateHeader({super.key, required this.title, this.date, this.pill})
    : assert((date == null) != (pill == null));

  final Widget title;
  final DateTime? date;
  final Widget? pill;

  @override
  Widget build(BuildContext context) {
    final trailing = pill ?? DatePill(date: date!);
    // Only at very large text, sooner on a narrow screen, is there no room
    // for both on one row.
    final narrow = MediaQuery.sizeOf(context).width < 360;
    if (MediaQuery.textScalerOf(context).scale(14) / 14 >
        (narrow ? 1.15 : 1.3)) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [title, trailing],
      );
    }
    return Row(
      children: [
        title,
        const SizedBox(width: 8),
        Expanded(
          child: Align(alignment: Alignment.centerRight, child: trailing),
        ),
      ],
    );
  }
}
