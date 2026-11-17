import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/fitness.dart';

extension DayTypeStyle on DayType {
  Color get color => switch (this) {
    DayType.push => FitnessColors.push,
    DayType.pull => FitnessColors.pull,
    DayType.legs => FitnessColors.legs,
    DayType.arms => FitnessColors.arms,
    DayType.upper => FitnessColors.upper,
    DayType.lower => FitnessColors.lower,
  };

  IconData get icon => switch (this) {
    DayType.push => Icons.arrow_upward_rounded,
    DayType.pull => Icons.arrow_downward_rounded,
    DayType.legs => Icons.directions_walk_rounded,
    DayType.arms => Icons.fitness_center_rounded,
    DayType.upper => Icons.keyboard_double_arrow_up_rounded,
    DayType.lower => Icons.keyboard_double_arrow_down_rounded,
  };
}

/// A day type's colour tile with its icon, like a category tile.
class DayTile extends StatelessWidget {
  const DayTile(this.type, {super.key, this.size = 40});

  final DayType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: type.color,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(type.icon, size: size * 0.55, color: AppColors.ink),
      ),
    );
  }
}

/// A figure in sans with tabular digits at [role]'s size, for numbers that
/// would otherwise land on a serif role.
TextStyle? numberStyle(TextStyle? role) => role?.copyWith(
  fontFamily: AppFonts.sans,
  fontWeight: FontWeight.w700,
  fontFeatures: AppFonts.tabular,
  letterSpacing: -0.5,
);

/// A small caps label over a section ("LAST SESSIONS").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.6),
      ),
    );
  }
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String weekday(DateTime d) => _weekdays[d.weekday - 1];

/// "Nov 12".
String shortDate(DateTime d) => '${_months[d.month - 1]} ${d.day}';

/// "Mon 16 Nov".
String dayDate(DateTime d) => '${weekday(d)} ${d.day} ${_months[d.month - 1]}';

/// "6:10 pm".
String clockTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} '
      '${d.hour < 12 ? 'am' : 'pm'}';
}

/// "24 min", "1 h 12 min".
String duration(DateTime from, DateTime to) {
  final m = to.difference(from).inMinutes.clamp(0, 24 * 60);
  if (m < 60) return '$m min';
  return '${m ~/ 60} h ${m % 60} min';
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// "Today", "Yesterday", "4 days ago", "3 weeks ago".
String ago(DateTime then, DateTime now) {
  final days = dateOnly(now).difference(dateOnly(then)).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 14) return '$days days ago';
  if (days < 60) return '${days ~/ 7} weeks ago';
  final months = days ~/ 30;
  return months < 24 ? '$months months ago' : '${days ~/ 365} years ago';
}

String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';
