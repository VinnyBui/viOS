import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/date_pill.dart';
import '../../../core/widgets/module_title.dart';
import '../data/fitness_providers.dart';
import '../domain/fitness.dart';
import 'fitness_widgets.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Fitness's second tab: a month of training days, then the last 12 weeks.
class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key});

  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  /// Months back from this one.
  var _back = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final log = ref.watch(fitnessLogProvider).value ?? FitnessLog.empty;
    final now = ref.watch(fitnessClockProvider)();
    final month = DateTime(now.year, now.month - _back);
    final earliest = log.sessions.isEmpty
        ? DateTime(now.year, now.month)
        : DateTime(
            log.sessions.last.startedAt.year,
            log.sessions.last.startedAt.month,
          );
    final canGoBack = month.isAfter(earliest);
    final days = log.trainedDays(month);
    final weekDays = log.daysPerWeek(now).last;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: DateHeader(
                title: const ModuleTitle(module: AppModule.fitness),
                date: now,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 0, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        month.year == now.year
                            ? _monthNames[month.month - 1]
                            : '${_monthNames[month.month - 1]} ${month.year}',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: canGoBack ? () => setState(() => _back++) : null,
                    tooltip: 'Previous month',
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    onPressed: _back > 0 ? () => setState(() => _back--) : null,
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Wrap(
                spacing: 32,
                runSpacing: 12,
                children: [
                  Stat(label: 'Days trained', value: '${days.length}'),
                  if (_back == 0) Stat(label: 'This week', value: '$weekDays'),
                  Stat(label: 'Time', value: shortLength(log.timeIn(month))),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
              child: _Calendar(
                month: month,
                trained: days,
                today: dateOnly(now),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 28, 8, 0),
              child: SectionLabel('Past 12 weeks'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: _Weeks(counts: log.daysPerWeek(now), now: now),
            ),
          ],
        ),
      ),
    );
  }
}

class _Calendar extends StatelessWidget {
  const _Calendar({
    required this.month,
    required this.trained,
    required this.today,
  });

  final DateTime month;
  final Set<int> trained;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lead = DateTime(month.year, month.month).weekday - 1;
    final count = DateTime(month.year, month.month + 1, 0).day;
    final cells = [
      for (var i = 0; i < lead; i++) null,
      for (var d = 1; d <= count; d++) d,
    ];
    return Semantics(
      container: true,
      label: trained.isEmpty
          ? 'No workouts this month'
          : 'Trained on the ${(trained.toList()..sort()).join(', ')}',
      excludeSemantics: true,
      child: Column(
        children: [
          Row(
            children: [
              for (final h in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                Expanded(
                  child: Text(
                    h,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.inkMuted,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var r = 0; r < (cells.length / 7).ceil(); r++)
            Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: _DayCell(
                      day: r * 7 + c < cells.length ? cells[r * 7 + c] : null,
                      month: month,
                      trained: trained,
                      today: today,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.month,
    required this.trained,
    required this.today,
  });

  final int? day;
  final DateTime month;
  final Set<int> trained;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final d = day;
    if (d == null) return const SizedBox(height: 44);
    final date = DateTime(month.year, month.month, d);
    final on = trained.contains(d);
    final isToday = date == today;
    final style = Theme.of(context).textTheme.labelLarge;
    return SizedBox(
      height: 44,
      child: Center(
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? AppColors.ink : null,
            border: isToday && !on
                ? Border.all(color: AppColors.ink, width: 1.5)
                : null,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$d',
              style: style?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: AppFonts.tabular,
                color: on
                    ? NightColors.ground
                    : date.isAfter(today)
                    ? AppColors.inkMuted
                    : AppColors.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Days trained per week as bars, this week on the right. Tapping a bar
/// names its week.
class _Weeks extends StatefulWidget {
  const _Weeks({required this.counts, required this.now});

  final List<int> counts;
  final DateTime now;

  @override
  State<_Weeks> createState() => _WeeksState();
}

class _WeeksState extends State<_Weeks> {
  int? _picked;

  static const _height = 130.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = widget.counts;
    final picked = _picked ?? counts.length - 1;
    final monday = weekStart(widget.now);
    DateTime start(int k) => DateTime(
      monday.year,
      monday.month,
      monday.day - 7 * (counts.length - 1 - k),
    );
    String label(int k) =>
        k == counts.length - 1 ? 'This week' : 'Week of ${shortDate(start(k))}';
    final grid = theme.textTheme.labelSmall?.copyWith(
      color: AppColors.inkMuted,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${label(picked)}: ${plural(counts[picked], 'day')}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: _height + 12,
          child: Stack(
            children: [
              for (final (v, y) in [(7, _height), (3.5, _height / 2)])
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: y,
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(height: 1, color: NightColors.rule),
                      ),
                      SizedBox(
                        width: 28,
                        child: Text(
                          v == 7 ? '7' : '3.5',
                          textAlign: TextAlign.right,
                          style: grid,
                        ),
                      ),
                    ],
                  ),
                ),
              Positioned.fill(
                right: 28,
                child: Container(
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: NightColors.rule)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (k, n) in counts.indexed)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: k == picked,
                            label: '${label(k)}, ${plural(n, 'day')}',
                            excludeSemantics: true,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(() => _picked = k),
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  width: 18,
                                  height: (n / 7 * _height).clamp(3, _height),
                                  decoration: BoxDecoration(
                                    color: k == picked
                                        ? AppColors.ink
                                        : AppColors.inkMuted,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(right: 28),
          child: Row(
            children: [
              for (var k = 0; k < counts.length; k++)
                Expanded(
                  child: Text(
                    // The month's short name under its first week.
                    k == 0 || start(k).month != start(k - 1).month
                        ? shortDate(start(k)).split(' ').first
                        : '',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: grid,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
