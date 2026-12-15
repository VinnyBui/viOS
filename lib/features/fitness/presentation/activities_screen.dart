import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/date_pill.dart';
import '../../../core/widgets/module_title.dart';
import '../../../core/widgets/press_scale.dart';
import '../data/fitness_providers.dart';
import '../domain/active_workout.dart';
import '../domain/fitness.dart';
import '../domain/fitness_repository.dart';
import 'fitness_widgets.dart';

/// Fitness's first tab: this week, then every workout, newest first.
class ActivitiesScreen extends ConsumerWidget {
  const ActivitiesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final data = ref.watch(fitnessLogProvider);
    final log = data.value;
    final active = ref.watch(workoutProvider);
    final pending = ref.watch(pendingUploadsProvider);
    final stuck = ref.watch(stuckUploadsProvider);
    final now = ref.watch(fitnessClockProvider)();
    final catalog = ref.watch(exerciseCatalogProvider).value;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          // Rows run edge to edge so their pressed highlight does too; each
          // pads its own content.
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 24, 0),
              child: DateHeader(
                title: const ModuleTitle(module: AppModule.fitness),
                date: now,
              ),
            ),
            if (active != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: _ResumeCard(
                  workout: active,
                  onTap: () => context.go(Routes.workout),
                  onDiscard: () => _confirmDiscard(context, ref, active),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: _ThisWeek(log: log, now: now),
            ),
            if (pending > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: Text(
                  pending == 1
                      ? '1 workout is saved on this phone and uploads when '
                            "you're online."
                      : '$pending workouts are saved on this phone and upload '
                            "when you're online.",
                  style: theme.textTheme.bodySmall,
                ),
              ),
            if (stuck > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: Text(
                  stuck == 1
                      ? "1 workout couldn't be uploaded. It stays on this "
                            'phone and is tried again each time you open '
                            'the app.'
                      : "$stuck workouts couldn't be uploaded. They stay on "
                            'this phone and are tried again each time you '
                            'open the app.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.seal,
                  ),
                ),
              ),
            if (data case AsyncError(:final error) when log == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                child: _LoadError(
                  message: error is FitnessFailure
                      ? error.message
                      : "Couldn't load your workouts. Try again.",
                  onRetry: () => ref.read(fitnessLogProvider.notifier).retry(),
                ),
              ),
            if (log != null && log.sessions.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
                child: Text(
                  'No workouts yet',
                  style: theme.textTheme.titleLarge,
                ),
              ),
            // Matching needs the library; without it the card has nothing to
            // offer.
            if (log != null && catalog != null && log.unmatched.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                child: _MatchCard(
                  log: log,
                  onTap: () => context.push(Routes.fitnessMatch),
                ),
              ),
            const SizedBox(height: 8),
            if (log != null)
              for (final day in groupByDay(log.sessions))
                _DaySection(
                  day: day,
                  log: log,
                  now: now,
                  onOpen: (w) => context.go(Routes.activity(w.id)),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDiscard(
    BuildContext context,
    WidgetRef ref,
    ActiveWorkout active,
  ) async {
    final discard = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Discard ${active.name}?',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  active.setCount == 0
                      ? 'Nothing is logged yet.'
                      : '${plural(active.setCount, 'set')} will be lost.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Keep it'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.seal,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Discard workout'),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (discard == true) ref.read(workoutProvider.notifier).discard();
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({
    required this.workout,
    required this.onTap,
    required this.onDiscard,
  });

  final ActiveWorkout workout;
  final VoidCallback onTap, onDiscard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sets = workout.setCount;
    return Material(
      color: NightColors.card,
      borderRadius: BorderRadius.circular(14),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 0, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Resume ${workout.name}',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const RecordingDot(),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Recording · '
                            '${sets == 0 ? 'no sets yet' : '${plural(sets, 'set')} so far'}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Discard ${workout.name}',
            onPressed: onDiscard,
            icon: const Icon(Icons.close, color: AppColors.ink),
          ),
        ],
      ),
    );
  }
}

/// Asks the user to match their exercises to the library, until every one is
/// matched or marked custom.
class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.log, required this.onTap});

  final FitnessLog log;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = log.exercises.length;
    final left = log.unmatched.length;
    return PressScale(
      child: Material(
        color: NightColors.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Match your ${plural(total, 'exercise')} to the library',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${total - left} done · $left to go',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right, color: AppColors.inkSoft),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Monday to Sunday of this week, a trained day a disc in its workout's colour.
class _ThisWeek extends StatelessWidget {
  const _ThisWeek({required this.log, required this.now});

  final FitnessLog? log;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final monday = weekStart(now);
    final today = dateOnly(now);
    final days = [
      for (var i = 0; i < 7; i++)
        DateTime(monday.year, monday.month, monday.day + i),
    ];
    final week = [
      for (final s in log?.sessions ?? const <Workout>[])
        if (!dateOnly(s.startedAt).isBefore(monday)) s,
    ];
    final trained = {for (final s in week) dateOnly(s.startedAt)};
    // Each trained day's disc: the colour of its first workout.
    final rings = <DateTime, Color>{};
    final named = <DateTime, String>{};
    if (log case final l?) {
      for (final s in [
        ...week,
      ]..sort((a, b) => b.startedAt.compareTo(a.startedAt))) {
        rings[dateOnly(s.startedAt)] = workoutColour(l, s.name);
        named[dateOnly(s.startedAt)] = s.name;
      }
    }
    final time = week.fold(Duration.zero, (t, s) => t + s.length);
    final line = trained.isEmpty
        ? 'Nothing yet'
        : '${plural(trained.length, 'day')} · ${shortLength(time)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            const SectionLabel('This week'),
            Text(line, style: theme.textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: 12),
        Semantics(
          container: true,
          label: trained.isEmpty
              ? 'No workouts this week'
              : 'This week: trained ${[for (final d in days)
                  if (trained.contains(d)) '${weekday(d)} (${named[d]})'].join(', ')}',
          excludeSemantics: true,
          child: Row(
            children: [
              for (final d in days)
                Expanded(
                  child: Column(
                    children: [
                      DayDot(
                        colour: trained.contains(d)
                            ? rings[d] ?? AppColors.ink
                            : null,
                        today: d == today,
                        future: d.isAfter(today),
                        child: _DayNumber(
                          d.day,
                          colour: trained.contains(d)
                              ? NightColors.ground
                              : d.isAfter(today)
                              ? AppColors.inkMuted
                              : AppColors.inkSoft,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Big text shrinks to its cell instead of running into
                      // the next day's label.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          d == today ? 'Today' : weekday(d),
                          maxLines: 1,
                          softWrap: false,
                          style: d == today
                              ? theme.textTheme.labelMedium?.copyWith(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.w600,
                                )
                              : theme.textTheme.labelMedium,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A date inside a [DayDot], shrunk to fit at big text.
class _DayNumber extends StatelessWidget {
  const _DayNumber(this.day, {required this.colour});

  final int day;
  final Color colour;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      '$day',
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: colour,
        fontWeight: FontWeight.w600,
        fontFeatures: AppFonts.tabular,
      ),
    ),
  );
}

/// One day's workouts under a label and that day's total.
class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.day,
    required this.log,
    required this.now,
    required this.onOpen,
  });

  final WorkoutDay day;
  final FitnessLog log;
  final DateTime now;
  final void Function(Workout) onOpen;

  @override
  Widget build(BuildContext context) {
    final when = ago(day.date, now);
    final label = when == 'Today' || when == 'Yesterday'
        ? when
        : dayDate(day.date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
          child: SectionLabel(label),
        ),
        for (final (i, w) in day.workouts.indexed)
          _WorkoutRow(
            workout: w,
            colour: workoutColour(log, w.name),
            first: i == 0,
            onTap: () => onOpen(w),
          ),
      ],
    );
  }
}

/// A workout on the list: its colour tile, name, and when, how long and how
/// many sets.
class _WorkoutRow extends StatelessWidget {
  const _WorkoutRow({
    required this.workout,
    required this.colour,
    required this.first,
    required this.onTap,
  });

  final Workout workout;
  final Color colour;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Each item stays whole and its dot sticks to it, so a wrapped line
    // breaks between items and never starts with a dot.
    final detail = [
      clockTime(workout.startedAt),
      shortLength(workout.length),
      plural(workout.setCount, 'set'),
    ].map((t) => t.replaceAll(' ', '\u00A0')).join('\u00A0· ');
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          decoration: BoxDecoration(
            border: first
                ? null
                : const Border(top: BorderSide(color: NightColors.rule)),
          ),
          child: Row(
            children: [
              WorkoutTile(colour: colour),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workout.name,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: AppFonts.tabular,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right,
                color: AppColors.inkSoft,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        const Icon(Icons.error_outline, color: AppColors.seal, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.seal),
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Try again')),
      ],
    );
  }
}
