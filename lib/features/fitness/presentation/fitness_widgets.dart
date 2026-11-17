import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/fitness.dart';

/// The red dot that means a workout is being recorded.
class RecordingDot extends StatelessWidget {
  const RecordingDot({super.key, this.size = 8});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: FitnessColors.record,
        shape: BoxShape.circle,
      ),
    ),
  );
}

/// A label over a figure: "Time" over "1h 12m".
class Stat extends StatelessWidget {
  const Stat({super.key, required this.label, required this.value});

  final String label, value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: '$label, $value',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          Text(value, style: numberStyle(theme.textTheme.titleLarge)),
        ],
      ),
    );
  }
}

/// One exercise's name, then a row per set: "Set 1   140 lb   10 reps".
class ExerciseSetRows extends StatelessWidget {
  const ExerciseSetRows({super.key, required this.name, required this.sets});

  final String name;
  final List<SetEntry> sets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unit = theme.textTheme.labelMedium?.copyWith(
      color: AppColors.inkSoft,
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: NightColors.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          for (final (k, s) in sets.indexed)
            Semantics(
              container: true,
              label:
                  'Set ${k + 1}, ${s.weight == 0 ? 'body weight' : '${formatWeight(s.weight)} pounds'}, '
                  '${plural(s.reps, 'rep')}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    SizedBox(
                      width: 56,
                      child: Text(
                        'Set ${k + 1}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.inkMuted,
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 104),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: s.weight == 0
                                  ? 'Body weight'
                                  : formatWeight(s.weight),
                              style: theme.textTheme.titleMedium,
                            ),
                            TextSpan(
                              text: s.weight == 0 ? '' : ' lb',
                              style: unit,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${s.reps}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppColors.inkSoft,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          TextSpan(text: ' reps', style: unit),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One set with its units, so the numbers can't be mixed up:
/// "140 lb × 10 reps", "Body weight × 12 reps". Numbers in [style], units
/// in soft ink.
class SetSummary extends StatelessWidget {
  const SetSummary(this.set, {super.key, this.style});

  final SetEntry set;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyMedium;
    final unit = base?.copyWith(
      color: AppColors.inkSoft,
      fontWeight: FontWeight.w400,
    );
    final body = set.weight == 0;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: body ? 'Body weight' : formatWeight(set.weight)),
          if (!body) TextSpan(text: ' lb', style: unit),
          TextSpan(text: ' × ', style: unit),
          TextSpan(text: '${set.reps}'),
          TextSpan(text: set.reps == 1 ? ' rep' : ' reps', style: unit),
        ],
      ),
      style: base,
      semanticsLabel:
          '${body ? 'body weight' : '${formatWeight(set.weight)} pounds'}, '
          '${plural(set.reps, 'rep')}',
    );
  }
}

/// "48m", "1h 12m".
String shortLength(Duration d) {
  final m = d.inMinutes.clamp(0, 24 * 60);
  if (m < 60) return '${m}m';
  return '${m ~/ 60}h ${m % 60}m';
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
