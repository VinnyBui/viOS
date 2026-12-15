import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/date_pill.dart';
import '../../../core/widgets/module_title.dart';
import '../data/fitness_providers.dart';
import '../domain/fitness.dart';
import 'exercises_screen.dart';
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
    final rings = {
      for (final w in log.firstOfDays(
        DateTime(month.year, month.month),
        DateTime(month.year, month.month + 1),
      ))
        w.startedAt.day: workoutColour(log, w.name),
    };
    final firsts = log.firstOfDays(
      DateTime(month.year, month.month),
      DateTime(month.year, month.month + 1),
    );
    final names = {for (final w in firsts) w.startedAt.day: w.name};
    final weeks = _weekBlocks(log, now);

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
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            month.year == now.year
                                ? _monthNames[month.month - 1]
                                : '${_monthNames[month.month - 1]} ${month.year}',
                            maxLines: 1,
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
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
                rings: rings,
                names: names,
                today: dateOnly(now),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 28, 8, 0),
              child: SectionLabel('Past 12 weeks'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: _Weeks(weeks: weeks, now: now),
            ),
            if (log.exercises.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: _ExercisesRow(
                  log: log,
                  total: ExercisesScreen.entries(
                    log,
                    ref.watch(exerciseCatalogProvider).value,
                  ).length,
                  onTap: () => context.push(Routes.fitnessExercises),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Exercises  30 · 18 to match": opens the list of every exercise.
class _ExercisesRow extends StatelessWidget {
  const _ExercisesRow({
    required this.log,
    required this.total,
    required this.onTap,
  });

  final FitnessLog log;

  /// Everything the Exercises screen lists: the library and the user's own.
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final left = log.unmatched.length;
    final detail = left == 0 ? '$total' : '$total · $left to match';
    return Semantics(
      button: true,
      label: 'Exercises, $detail',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          // 8 + the list's 16 puts the text on the section labels' edge.
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Exercises',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(detail, style: theme.textTheme.bodySmall),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, color: AppColors.inkSoft),
            ],
          ),
        ),
      ),
    );
  }
}

class _Calendar extends StatelessWidget {
  const _Calendar({
    required this.month,
    required this.trained,
    required this.rings,
    required this.names,
    required this.today,
  });

  final DateTime month;
  final Set<int> trained;

  /// The workout that stands for each trained day, for the spoken label.
  final Map<int, String> names;

  /// The ring colour of each trained day of the month.
  final Map<int, Color> rings;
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
          : 'Trained on the ${[for (final d in trained.toList()..sort()) names[d] == null ? '$d' : '$d (${names[d]})'].join(', ')}',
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
                      rings: rings,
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
    required this.rings,
    required this.today,
  });

  final int? day;
  final DateTime month;
  final Set<int> trained;
  final Map<int, Color> rings;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final d = day;
    if (d == null) return const SizedBox(height: 44);
    final date = DateTime(month.year, month.month, d);
    final on = trained.contains(d);
    final isToday = date == today;
    final style = Theme.of(context).textTheme.labelLarge;
    final number = FittedBox(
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
    );
    return SizedBox(
      height: 44,
      child: Center(
        child: on
            ? RingDot(colour: rings[d] ?? AppColors.ink, child: number)
            : Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: isToday
                      ? Border.all(color: AppColors.ink, width: 1.5)
                      : null,
                ),
                child: number,
              ),
      ),
    );
  }
}

/// One trained day in a week: its workout's colour slot and name.
typedef _Block = ({int slot, String name});

/// The last [weeks] weeks, oldest first, each as one block per trained day
/// in slot order (so neighbouring colours stay tellable apart).
List<List<_Block>> _weekBlocks(FitnessLog log, DateTime now, {int weeks = 12}) {
  final monday = weekStart(now);
  return [
    for (var k = weeks - 1; k >= 0; k--)
      [
        for (final w in log.firstOfDays(
          DateTime(monday.year, monday.month, monday.day - 7 * k),
          DateTime(monday.year, monday.month, monday.day - 7 * k + 7),
        ))
          (slot: log.colourOf(w.name) % workoutPaletteSize, name: w.name),
      ]..sort(_bySlot),
  ];
}

int _bySlot(_Block a, _Block b) =>
    a.slot != b.slot ? a.slot - b.slot : a.name.compareTo(b.name);

/// The workouts in [weeks], once each, in slot order.
List<_Block> _key(List<List<_Block>> weeks) {
  final seen = <String>{};
  return [
    for (final w in weeks)
      for (final b in w)
        if (seen.add(nameKey(b.name))) b,
  ]..sort(_bySlot);
}

/// Days trained per week as stacked colour blocks, this week on the right.
/// Tapping a bar names its week.
class _Weeks extends StatefulWidget {
  const _Weeks({required this.weeks, required this.now});

  final List<List<_Block>> weeks;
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
    final weeks = widget.weeks;
    final counts = [for (final w in weeks) w.length];
    final key = _key(weeks);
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
                // Twelve bars leave about 26dp each, so the whole chart takes
                // the touch: tap anywhere, or slide across the weeks.
                child: LayoutBuilder(
                  builder: (context, box) {
                    void pick(double dx) {
                      final k = (dx / box.maxWidth * counts.length)
                          .floor()
                          .clamp(0, counts.length - 1);
                      if (k == picked) return;
                      HapticFeedback.selectionClick();
                      setState(() => _picked = k);
                    }

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => pick(d.localPosition.dx),
                      onHorizontalDragStart: (d) => pick(d.localPosition.dx),
                      onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
                      child: Container(
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: NightColors.rule),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final (k, n) in counts.indexed)
                              Expanded(
                                child: Semantics(
                                  button: true,
                                  selected: k == picked,
                                  label:
                                      '${label(k)}, ${plural(n, 'day')}'
                                      '${n == 0 ? '' : ': ${_names(weeks[k])}'}',
                                  excludeSemantics: true,
                                  onTap: () => setState(() => _picked = k),
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: _Bar(
                                      blocks: weeks[k],
                                      picked: k == picked,
                                      height: _height,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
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
        if (key.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 28, 0),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [for (final b in key) _KeyItem(b)],
            ),
          ),
      ],
    );
  }

  /// The week's workouts, once each, in slot order.
  static String _names(List<_Block> blocks) {
    final seen = <String>{};
    return [
      for (final b in blocks)
        if (seen.add(nameKey(b.name))) b.name,
    ].join(', ');
  }
}

/// One week: a block per trained day, bottom to top in slot order, with 2px
/// gaps and the top one rounded. Weeks that aren't picked are dimmed.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.blocks,
    required this.picked,
    required this.height,
  });

  static const _gap = 2.0;

  final List<_Block> blocks;
  final bool picked;
  final double height;

  @override
  Widget build(BuildContext context) {
    final n = blocks.length;
    if (n == 0) {
      return Container(
        width: 18,
        height: 3,
        color: picked ? AppColors.ink : AppColors.inkMuted,
      );
    }
    final block = (n / 7 * height - _gap * (n - 1)) / n;
    return Opacity(
      opacity: picked ? 1 : 0.8,
      child: SizedBox(
        width: 18,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, b) in blocks.reversed.indexed) ...[
              if (i > 0) const SizedBox(height: _gap),
              Container(
                height: block,
                decoration: BoxDecoration(
                  color: FitnessColors.workout[b.slot],
                  borderRadius: i == 0
                      ? const BorderRadius.vertical(top: Radius.circular(4))
                      : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KeyItem extends StatelessWidget {
  const _KeyItem(this.block);

  final _Block block;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: FitnessColors.workout[block.slot],
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            block.name,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: AppColors.inkSoft),
          ),
        ),
      ],
    );
  }
}
