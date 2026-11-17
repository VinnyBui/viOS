import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/module_title.dart';
import '../data/fitness_providers.dart';
import '../domain/active_workout.dart';
import '../domain/fitness.dart';
import '../domain/fitness_repository.dart';
import 'fitness_widgets.dart';

class FitnessHomeScreen extends ConsumerWidget {
  const FitnessHomeScreen({super.key});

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
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: ModuleTitle(module: AppModule.fitness),
            ),
            if (active != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
                child: _ResumeCard(
                  workout: active,
                  onTap: () => context.go(Routes.workout),
                  onDiscard: () => _confirmDiscard(context, ref, active),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 28, 8, 0),
              child: _LastWeek(log: log, now: now),
            ),
            if (pending > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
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
                padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
                child: _LoadError(
                  message: error is FitnessFailure
                      ? error.message
                      : "Couldn't load your workouts. Try again.",
                  onRetry: () => ref.read(fitnessLogProvider.notifier).retry(),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 32, 8, 4),
              child: Semantics(
                header: true,
                child: Text(
                  'Start a workout',
                  style: theme.textTheme.headlineSmall,
                ),
              ),
            ),
            for (final type in DayType.values)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: _DayRow(
                  type: type,
                  last: switch (log?.lastOf(type)) {
                    final w? => ago(w.startedAt, now),
                    null when log != null => 'Not done yet',
                    null => '',
                  },
                  onTap: () => _start(context, ref, type),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _start(BuildContext context, WidgetRef ref, DayType type) async {
    final active = ref.read(workoutProvider);
    if (active != null) {
      final replace = await _askReplace(context, active, type);
      if (replace == null || !context.mounted) return;
      if (!replace) {
        context.go(Routes.workout);
        return;
      }
    }
    HapticFeedback.selectionClick();
    ref
        .read(workoutProvider.notifier)
        .start(type, ref.read(fitnessLogProvider).value ?? FitnessLog.empty);
    context.go(Routes.workout);
  }

  void _confirmDiscard(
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
        final open = active.dayType.label;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Discard $open?', style: theme.textTheme.headlineSmall),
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
                  child: Text('Keep $open'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.seal,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text('Discard $open'),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (discard != true) return;
    ref.read(workoutProvider.notifier).discard();
  }

  /// true: drop the open workout and start [type]. false: go back to it.
  Future<bool?> _askReplace(
    BuildContext context,
    ActiveWorkout active,
    DayType type,
  ) {
    return showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        final open = active.dayType.label;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '$open is still open',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  active.setCount == 0
                      ? 'No sets logged yet.'
                      : '${plural(active.setCount, 'set')} logged so far.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text('Back to $open'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.seal,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text('Discard $open and start ${type.label}'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({
    required this.workout,
    required this.onTap,
    required this.onDiscard,
  });

  final ActiveWorkout workout;
  final VoidCallback onTap;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sets = workout.setCount;
    return Material(
      color: NightColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              DayTile(workout.dayType),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Resume ${workout.dayType.label}',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      '${sets == 0 ? 'No sets yet' : '${plural(sets, 'set')} so far'}'
                      ' · started ${clockTime(workout.startedAt)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Discard ${workout.dayType.label}',
                onPressed: onDiscard,
                icon: const Icon(Icons.close, color: AppColors.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The last seven days, today on the right, each trained day a dot in its
/// day type's colour.
class _LastWeek extends StatelessWidget {
  const _LastWeek({required this.log, required this.now});

  final FitnessLog? log;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = dateOnly(now);
    final days = [
      for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i)),
    ];
    DayType? trained(DateTime day) {
      for (final w in log?.sessions ?? const <Workout>[]) {
        if (dateOnly(w.startedAt) == day) return w.dayType;
      }
      return null;
    }

    final summary = [
      for (final d in days)
        if (trained(d) case final t?) '${weekday(d)} ${t.label}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Last 7 days'),
        const SizedBox(height: 12),
        Semantics(
          label: summary.isEmpty
              ? 'No workouts in the last 7 days'
              : 'Last 7 days: ${summary.join(', ')}',
          excludeSemantics: true,
          child: Row(
            children: [
              for (final d in days)
                Expanded(
                  child: _Day(
                    day: d,
                    type: trained(d),
                    isToday: d == today,
                    theme: theme,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.type,
    required this.isToday,
    required this.theme,
  });

  final DateTime day;
  final DayType? type;
  final bool isToday;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: type?.color ?? (isToday ? null : NightColors.card),
            border: isToday && type == null
                ? Border.all(color: AppColors.ink, width: 1.5)
                : null,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          isToday ? 'Today' : weekday(day),
          maxLines: 1,
          overflow: TextOverflow.visible,
          softWrap: false,
          style: isToday
              ? theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w600,
                )
              : theme.textTheme.labelMedium,
        ),
        if (type case final t?)
          Text(
            t.label,
            maxLines: 1,
            softWrap: false,
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.type, required this.last, required this.onTap});

  final DayType type;
  final String last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: NightColors.rule)),
        ),
        child: Row(
          children: [
            DayTile(type),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    type.label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (last.isNotEmpty)
                    Text(last, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.inkSoft),
          ],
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
