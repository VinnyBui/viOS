import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/date_pill.dart';
import '../../../core/widgets/module_title.dart';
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
    final now = ref.watch(fitnessClockProvider)();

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
            const SizedBox(height: 8),
            for (final w in log?.sessions ?? const <Workout>[])
              _ActivityItem(
                workout: w,
                log: log!,
                now: now,
                onTap: () => context.go(Routes.activity(w.id)),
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

/// Monday to Sunday of this week, a trained day filled in paper white.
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
                  if (trained.contains(d)) weekday(d)].join(', ')}',
          excludeSemantics: true,
          child: Row(
            children: [
              for (final d in days)
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: trained.contains(d)
                              ? AppColors.ink
                              : d.isAfter(today)
                              ? null
                              : NightColors.card,
                          border: trained.contains(d)
                              ? null
                              : d == today
                              ? Border.all(color: AppColors.ink, width: 1.5)
                              : d.isAfter(today)
                              ? Border.all(color: NightColors.rule)
                              : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        d == today ? 'Today' : weekday(d),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        style: d == today
                            ? theme.textTheme.labelMedium?.copyWith(
                                color: AppColors.ink,
                                fontWeight: FontWeight.w600,
                              )
                            : theme.textTheme.labelMedium,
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

/// One past workout: when, its name, time and sets, and up to six
/// exercises with their best set.
class _ActivityItem extends StatelessWidget {
  const _ActivityItem({
    required this.workout,
    required this.log,
    required this.now,
    required this.onTap,
  });

  static const _shown = 6;

  final Workout workout;
  final FitnessLog log;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final when = ago(workout.startedAt, now);
    final day = when == 'Today' || when == 'Yesterday'
        ? when
        : dayDate(workout.startedAt);
    final shown = workout.exercises.take(_shown).toList();
    final more = workout.exercises.length - shown.length;

    // A night-card band edge to edge, with ground showing between bands so
    // stacked workouts read apart.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: NightColors.card,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$day · ${clockTime(workout.startedAt)}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(workout.name, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 28,
                  runSpacing: 8,
                  children: [
                    Stat(label: 'Time', value: shortLength(workout.length)),
                    Stat(label: 'Sets', value: '${workout.setCount}'),
                  ],
                ),
                const SizedBox(height: 12),
                for (final e in shown)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    // The set moves under the name when both don't fit.
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      children: [
                        Text(
                          log.exercise(e.exerciseId)?.name ?? 'Exercise',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.inkSoft,
                          ),
                        ),
                        if (e.sets.isNotEmpty)
                          SetSummary(
                            bestSet(e.sets),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                if (more > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '+$more more',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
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
