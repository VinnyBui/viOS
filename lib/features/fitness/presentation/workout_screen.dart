import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/press_in.dart';
import '../data/fitness_providers.dart';
import '../domain/active_workout.dart';
import '../domain/fitness.dart';
import '../domain/fitness_repository.dart';
import 'exercise_picker.dart';
import 'fitness_widgets.dart';

enum _Mode { log, list, done }

/// Logs the open workout one exercise at a time; the bars at the top open
/// the whole workout, and Finish shows it before saving.
class WorkoutScreen extends ConsumerStatefulWidget {
  const WorkoutScreen({super.key});

  @override
  ConsumerState<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends ConsumerState<WorkoutScreen> {
  var _mode = _Mode.log;

  /// The set being changed, on the current exercise.
  int? _editing;
  var _saving = false;

  WorkoutController get _ctrl => ref.read(workoutProvider.notifier);

  FitnessLog get _log => ref.read(fitnessLogProvider).value ?? FitnessLog.empty;

  void _show(_Mode mode) => setState(() {
    _mode = mode;
    _editing = null;
  });

  void _change(ActiveWorkout Function(ActiveWorkout) edit) =>
      _ctrl.change(edit);

  /// The log with the workout's own exercises in it, so one made in this
  /// workout is on offer again after a swap.
  FitnessLog _logWith(ActiveWorkout w) => _log.merge(const [], w.exercises);

  Future<void> _addExercise(ActiveWorkout w) async {
    final picked = await pickExercise(
      context,
      log: _logWith(w),
      catalog: ref.read(exerciseCatalogProvider).value,
      workoutName: w.name,
      now: ref.read(fitnessClockProvider)(),
      skip: {for (final e in w.exercises) e.id},
      usage: _log.usage,
      onDelete: _deleteExercise,
    );
    if (picked == null) return;
    _change((w) => w.add(picked, _log));
    _show(_Mode.log);
  }

  Future<void> _deleteExercise(Exercise e) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(fitnessLogProvider.notifier).deleteExercise(e.id);
    } on FitnessFailure catch (f) {
      messenger.showSnackBar(SnackBar(content: Text(f.message)));
    }
  }

  Future<void> _swap(ActiveWorkout w, int i) async {
    final picked = await pickExercise(
      context,
      log: _logWith(w),
      catalog: ref.read(exerciseCatalogProvider).value,
      workoutName: w.name,
      now: ref.read(fitnessClockProvider)(),
      skip: {for (final e in w.exercises) e.id},
      usage: _log.usage,
      onDelete: _deleteExercise,
      title: 'Swap ${w.items[i].exercise.name}',
    );
    if (picked == null) return;
    _change((w) => w.swap(i, picked, _log));
  }

  Future<void> _typeWeight(double current) async {
    final typed = await showModalBottomSheet<double>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      builder: (context) => _WeightPad(start: current),
    );
    if (typed != null) _change((w) => w.setWeight(typed));
  }

  void _logSet() {
    HapticFeedback.lightImpact();
    final editing = _editing;
    _change((w) => editing == null ? w.logSet() : w.replaceSet(editing));
    setState(() => _editing = null);
  }

  void _deleteSet(ActiveWorkout w, int i) {
    final item = w.current!;
    final set = item.sets[i];
    setState(() => _editing = null);
    _change((w) => w.deleteSet(i));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted set ${i + 1}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                _change((w) => w.restoreSet(item.exercise.id, i, set)),
          ),
        ),
      );
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    await _ctrl.finish();
    if (mounted) context.go(Routes.fitness);
  }

  @override
  Widget build(BuildContext context) {
    final workout = ref.watch(workoutProvider);
    ref.watch(fitnessLogProvider);
    // Loaded here so the picker has the library the moment it opens.
    ref.watch(exerciseCatalogProvider);
    if (workout == null) {
      // Finished or discarded somewhere else: nothing to log here.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_saving) context.go(Routes.fitness);
      });
      return const Scaffold();
    }
    final now = ref.watch(fitnessClockProvider)();

    return PopScope(
      canPop: _mode == _Mode.log,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _show(_Mode.log);
      },
      child: Scaffold(
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: Motion.fast,
            switchInCurve: Motion.easeOut,
            child: switch (_mode) {
              _Mode.log => _LogView(
                key: const ValueKey(_Mode.log),
                workout: workout,
                log: _log,
                now: now,
                editing: _editing,
                onLeave: () => context.go(Routes.fitness),
                onFinish: () => _show(_Mode.done),
                onList: () => _show(_Mode.list),
                onGo: (i) {
                  setState(() => _editing = null);
                  _change((w) => w.goTo(i));
                },
                onAdd: () => _addExercise(workout),
                onPickSet: (i) {
                  if (_editing == i) {
                    setState(() => _editing = null);
                    return;
                  }
                  setState(() => _editing = i);
                  _change((w) => w.pickSet(i));
                },
                onDeleteSet: (i) => _deleteSet(workout, i),
                onWeightStep: (by) => _change((w) => w.stepWeight(by)),
                onRepsStep: (by) => _change((w) => w.stepReps(by)),
                onTypeWeight: () => _typeWeight(workout.current?.weight ?? 0),
                onLog: _logSet,
              ),
              _Mode.list => _ListView(
                key: const ValueKey(_Mode.list),
                workout: workout,
                log: _log,
                now: now,
                onBack: () => _show(_Mode.log),
                onFinish: () => _show(_Mode.done),
                onOpen: (i) {
                  _change((w) => w.goTo(i));
                  _show(_Mode.log);
                },
                onAdd: () => _addExercise(workout),
                onSwap: (i) => _swap(workout, i),
                onRemove: (i) => _change((w) => w.remove(i)),
                onMove: (from, to) => _change((w) => w.move(from, to)),
              ),
              _Mode.done => _DoneView(
                key: const ValueKey(_Mode.done),
                workout: workout,
                now: now,
                saving: _saving,
                onBack: () => _show(_Mode.log),
                onSave: _finish,
              ),
            },
          ),
        ),
      ),
    );
  }
}

/// Back on the left, the day and how long it's been, and an action right.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.workout,
    required this.now,
    required this.leading,
    required this.leadingLabel,
    required this.onLeading,
    this.title,
    this.onFinish,
  });

  final ActiveWorkout workout;
  final DateTime now;
  final IconData leading;
  final String leadingLabel;
  final VoidCallback onLeading;
  final String? title;
  final VoidCallback? onFinish;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: onLeading,
            tooltip: leadingLabel,
            icon: Icon(leading, color: AppColors.ink),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title ?? workout.name, style: theme.textTheme.titleLarge),
                Row(
                  children: [
                    const RecordingDot(),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Recording · ${duration(workout.startedAt, now)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (onFinish case final finish?)
            OutlinedButton(
              onPressed: finish,
              // Finish stops the recording, so it wears the recording red.
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: FitnessColors.record),
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                textStyle: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Finish'),
            ),
        ],
      ),
    );
  }
}

class _LogView extends StatelessWidget {
  const _LogView({
    super.key,
    required this.workout,
    required this.log,
    required this.now,
    required this.editing,
    required this.onLeave,
    required this.onFinish,
    required this.onList,
    required this.onGo,
    required this.onAdd,
    required this.onPickSet,
    required this.onDeleteSet,
    required this.onWeightStep,
    required this.onRepsStep,
    required this.onTypeWeight,
    required this.onLog,
  });

  final ActiveWorkout workout;
  final FitnessLog log;
  final DateTime now;
  final int? editing;
  final VoidCallback onLeave, onFinish, onList, onAdd, onTypeWeight, onLog;
  final ValueChanged<int> onGo, onPickSet, onDeleteSet, onRepsStep;
  final ValueChanged<double> onWeightStep;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = workout.current;
    final top = _TopBar(
      workout: workout,
      now: now,
      leading: Icons.expand_more,
      leadingLabel: 'Leave workout',
      onLeading: onLeave,
      onFinish: onFinish,
    );

    if (item == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          top,
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
              children: [
                Text('No exercises yet', style: theme.textTheme.titleLarge),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: FilledButton(
              onPressed: onAdd,
              child: const Text('Add exercise'),
            ),
          ),
        ],
      );
    }

    final history = log.historyOf(item.exercise.id);
    // Last time's sets past the ones logged, greyed, to aim at.
    final ghosts = history.isEmpty
        ? const <SetEntry>[]
        : history.first.sets.skip(item.sets.length).toList();
    final i = workout.index;
    final count = workout.items.length;

    final head = <Widget>[
      Row(
        children: [
          IconButton(
            onPressed: i > 0 ? () => onGo(i - 1) : null,
            tooltip: 'Previous exercise',
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Exercise ${i + 1} of $count. Show the workout',
              excludeSemantics: true,
              child: PressFill(
                onTap: onList,
                radius: BorderRadius.circular(14),
                child: SizedBox(height: 48, child: _Progress(workout: workout)),
              ),
            ),
          ),
          // On the last exercise, "next" means adding one.
          if (i < count - 1)
            IconButton(
              onPressed: () => onGo(i + 1),
              tooltip: 'Next exercise',
              icon: const Icon(Icons.chevron_right),
            )
          else
            IconButton(
              onPressed: onAdd,
              tooltip: 'Add exercise',
              style: IconButton.styleFrom(
                backgroundColor: NightColors.card,
                fixedSize: const Size(40, 40),
                minimumSize: const Size(40, 40),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              icon: const Icon(Icons.add, size: 20, color: AppColors.ink),
            ),
        ],
      ),
      const SizedBox(height: 4),
      Text(item.exercise.name, style: theme.textTheme.headlineMedium),
      _LastTime(key: ValueKey(item.exercise.id), history: history),
      const SizedBox(height: 20),
      const SectionLabel('Today'),
      const SizedBox(height: 4),
      if (item.sets.isEmpty && ghosts.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'No sets yet',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.inkMuted,
            ),
          ),
        ),
    ];
    // Rows run edge to edge so their pressed highlight does too; each pads
    // its own content. Everything else sits in the 24dp gutter.
    final body = <Widget>[
      for (final w in head)
        w is _LastTime
            ? w
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: w,
              ),
      if (item.sets.isNotEmpty || ghosts.isNotEmpty) const SetColumnsHeader(),
      for (final (k, s) in item.sets.indexed)
        _SetRow(
          number: k + 1,
          set: s,
          editing: editing == k,
          onTap: () => onPickSet(k),
          onDelete: () => onDeleteSet(k),
        ),
      for (final (k, s) in ghosts.indexed)
        _GhostRow(number: item.sets.length + k + 1, set: s),
    ];

    List<Widget> controls(double side) => [
      Padding(
        padding: EdgeInsets.fromLTRB(side, 8, side, 0),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: _Stepper(
                value: formatWeight(item.weight),
                unit: 'lbs',
                valueLabel: '${formatWeight(item.weight)} pounds',
                less: 'Weight down 2.5',
                more: 'Weight up 2.5',
                onLess: () => onWeightStep(-2.5),
                onMore: () => onWeightStep(2.5),
                onTap: onTypeWeight,
                tapLabel: 'Type a weight',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 4,
              child: _Stepper(
                value: '${item.reps}',
                unit: 'reps',
                valueLabel: '${item.reps} reps',
                less: 'One rep fewer',
                more: 'One rep more',
                onLess: () => onRepsStep(-1),
                onMore: () => onRepsStep(1),
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(side, 12, side, 24),
        child: FilledButton(
          onPressed: onLog,
          child: Text(
            editing == null
                ? 'Log set ${item.sets.length + 1}'
                : 'Save set ${editing! + 1}',
          ),
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, box) {
        // Pinned under the thumb normally; with big text or a short screen
        // they scroll with the rest instead of squeezing it out.
        final pinned =
            box.maxHeight >= 560 &&
            MediaQuery.textScalerOf(context).scale(10) <= 13;
        if (!pinned) {
          return ListView(
            children: [
              top,
              const SizedBox(height: 12),
              ...body,
              ...controls(24),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            top,
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
                children: body,
              ),
            ),
            ...controls(24),
          ],
        );
      },
    );
  }
}

/// A bar per exercise: ink for this one, soft ink for ones with sets, then
/// "2 of 6".
class _Progress extends StatelessWidget {
  const _Progress({required this.workout});

  final ActiveWorkout workout;

  @override
  Widget build(BuildContext context) {
    final items = workout.items;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 5,
            runSpacing: 5,
            children: [
              for (final (k, item) in items.indexed)
                AnimatedContainer(
                  duration: Motion.fast,
                  width: 18,
                  height: 4,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    color: k == workout.index
                        ? AppColors.ink
                        : item.sets.isNotEmpty
                        ? AppColors.inkMuted
                        : NightColors.rule,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${workout.index + 1} of ${items.length}',
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ],
    );
  }
}

/// "120 × 12 · 130 × 10, 10", with the unit said once after it.
InlineSpan _lastSpan(ThemeData theme, List<SetEntry> sets) {
  final soft = theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkSoft);
  final bodyOnly = sets.every((s) => s.weight == 0);
  return TextSpan(
    children: [
      TextSpan(
        text: compactLine(sets),
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      if (!bodyOnly) TextSpan(text: ' (lbs × reps)', style: soft),
    ],
  );
}

/// One line under the exercise: the last time it was done. Tapping it opens
/// the times before that.
class _LastTime extends StatefulWidget {
  const _LastTime({super.key, required this.history});

  final List<PastSession> history;

  @override
  State<_LastTime> createState() => _LastTimeState();
}

class _LastTimeState extends State<_LastTime> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final history = widget.history;
    final soft = theme.textTheme.bodyMedium?.copyWith(
      color: AppColors.inkMuted,
    );
    if (history.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Text('First time. Nothing to compare yet.', style: soft),
      );
    }
    final last = history.first;
    final move = Motion.reduced(context) ? Duration.zero : Motion.fast;
    // The line itself is the last time, so the table starts at the one before.
    final earlier = history.skip(1).toList();
    final expandable = earlier.isNotEmpty;
    final Widget more = _open
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SetColumnsHeader(first: 'DATE', firstWidth: 72),
              for (final h in earlier) _HistoryRow(session: h),
            ],
          )
        : const SizedBox(width: double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: expandable,
          expanded: expandable ? _open : null,
          label:
              'Last time, ${shortDate(last.date)}: ${notesLine(last.sets)}'
              '${expandable ? '. ${_open ? 'Hide' : 'Show'} '
                        'the ${earlier.length} before' : ''}',
          excludeSemantics: true,
          child: InkWell(
            onTap: expandable ? () => setState(() => _open = !_open) : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Last time · ${shortDate(last.date)} · ',
                              style: soft,
                            ),
                            _lastSpan(theme, last.sets),
                          ],
                        ),
                      ),
                    ),
                    if (expandable)
                      AnimatedRotation(
                        turns: _open ? 0.5 : 0,
                        duration: move,
                        child: const Icon(
                          Icons.expand_more,
                          size: 20,
                          color: AppColors.inkSoft,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (move == Duration.zero)
          more
        else
          AnimatedSize(
            duration: move,
            curve: Motion.easeOut,
            alignment: Alignment.topCenter,
            child: more,
          ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.session});

  final PastSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: '${shortDate(session.date)}: ${notesLine(session.sets)}',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: NightColors.rule)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 72,
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  shortDate(session.date),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final g in setGroups(session.sets))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        compactLine([
                          for (final r in g.reps)
                            SetEntry(id: '', weight: g.weight, reps: r),
                        ]),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A set from last time not matched yet today.
class _GhostRow extends StatelessWidget {
  const _GhostRow({required this.number, required this.set});

  final int number;
  final SetEntry set;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = set.weight == 0;
    return Semantics(
      container: true,
      label:
          'Set $number last time: '
          '${body ? 'body weight' : '${formatWeight(set.weight)} pounds'}, '
          '${set.reps} reps',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: NightColors.rule)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              child: Text(
                '$number',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.inkMuted,
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text.rich(
                setSpan(set, setLineStyle(theme), ink: AppColors.inkMuted),
              ),
            ),
            Flexible(
              child: Text(
                'last time',
                textAlign: TextAlign.end,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.inkMuted,
                ),
              ),
            ),
            const SizedBox(width: 40),
          ],
        ),
      ),
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.number,
    required this.set,
    required this.editing,
    required this.onTap,
    required this.onDelete,
  });

  final int number;
  final SetEntry set;
  final bool editing;
  final VoidCallback onTap, onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Full width, so the pressed highlight and the editing fill reach the
    // screen edges; the content pads itself.
    final row = AnimatedContainer(
      duration: Motion.fast,
      decoration: BoxDecoration(
        color: editing ? NightColors.card : null,
        border: editing
            ? null
            : const Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: Semantics(
        button: true,
        selected: editing,
        label:
            'Set $number, ${formatWeight(set.weight)} pounds, '
            '${set.reps} reps. ${editing ? 'Being changed' : 'Tap to change'}',
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                SizedBox(
                  width: 40,
                  child: Text(
                    '$number',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.inkMuted,
                    ),
                  ),
                ),
                Expanded(child: Text.rich(setSpan(set, setLineStyle(theme)))),
                if (editing)
                  IconButton(
                    onPressed: onDelete,
                    tooltip: 'Delete set $number',
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppColors.seal,
                    ),
                  )
                else
                  const SizedBox(
                    width: 48,
                    child: Icon(Icons.check, size: 20, color: AppColors.teal),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return Dismissible(
      key: ValueKey(set.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: const DeleteTile(),
      child: row,
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.unit,
    required this.valueLabel,
    required this.less,
    required this.more,
    required this.onLess,
    required this.onMore,
    this.onTap,
    this.tapLabel,
  });

  final String value, unit, valueLabel, less, more;
  final VoidCallback onLess, onMore;
  final VoidCallback? onTap;
  final String? tapLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final middle = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: numberStyle(theme.textTheme.headlineSmall),
          ),
        ),
        Text(
          onTap == null ? unit : '$unit · tap to type',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall,
        ),
      ],
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      decoration: BoxDecoration(
        color: NightColors.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onLess,
            tooltip: less,
            icon: const Icon(Icons.remove, color: AppColors.ink),
          ),
          Expanded(
            child: onTap == null
                ? Semantics(
                    label: valueLabel,
                    excludeSemantics: true,
                    child: middle,
                  )
                : Semantics(
                    button: true,
                    label: '$valueLabel. $tapLabel',
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: onTap,
                      borderRadius: BorderRadius.circular(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 64),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: middle,
                        ),
                      ),
                    ),
                  ),
          ),
          IconButton(
            onPressed: onMore,
            tooltip: more,
            icon: const Icon(Icons.add, color: AppColors.ink),
          ),
        ],
      ),
    );
  }
}

/// A number pad for typing a weight straight in.
class _WeightPad extends StatefulWidget {
  const _WeightPad({required this.start});

  final double start;

  @override
  State<_WeightPad> createState() => _WeightPadState();
}

class _WeightPadState extends State<_WeightPad> {
  var _typed = '';

  void _press(String key) {
    setState(() {
      if (key == '.') {
        if (_typed.contains('.')) return;
        _typed = _typed.isEmpty ? '0.' : '$_typed.';
        return;
      }
      final dot = _typed.indexOf('.');
      if (dot >= 0 && _typed.length - dot > 2) return;
      if (dot < 0 && _typed.replaceFirst(RegExp(r'^0+'), '').length >= 5) {
        return;
      }
      _typed = _typed == '0' ? key : '$_typed$key';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = double.tryParse(_typed);
    final keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0'];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Weight',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              label: _typed.isEmpty ? 'No weight typed' : '$_typed pounds',
              excludeSemantics: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      _typed.isEmpty ? formatWeight(widget.start) : _typed,
                      style: theme.textTheme.displayLarge?.copyWith(
                        color: _typed.isEmpty ? AppColors.inkMuted : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('lbs', style: theme.textTheme.titleMedium),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              childAspectRatio: 2.2,
              children: [
                for (final k in keys)
                  TextButton(
                    onPressed: () => _press(k),
                    style: TextButton.styleFrom(
                      textStyle: numberStyle(theme.textTheme.headlineSmall)
                          ?.copyWith(fontWeight: FontWeight.w500),
                    ),
                    child: Text(k, semanticsLabel: k == '.' ? 'Point' : k),
                  ),
                IconButton(
                  onPressed: _typed.isEmpty
                      ? null
                      : () => setState(
                          () => _typed = _typed.substring(0, _typed.length - 1),
                        ),
                  tooltip: 'Delete',
                  icon: const Icon(Icons.backspace_outlined),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: value == null
                  ? null
                  : () => Navigator.of(context).pop(value),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListView extends StatelessWidget {
  const _ListView({
    super.key,
    required this.workout,
    required this.log,
    required this.now,
    required this.onBack,
    required this.onFinish,
    required this.onOpen,
    required this.onAdd,
    required this.onSwap,
    required this.onRemove,
    required this.onMove,
  });

  final ActiveWorkout workout;
  final FitnessLog log;
  final DateTime now;
  final VoidCallback onBack, onFinish, onAdd;
  final ValueChanged<int> onOpen, onSwap, onRemove;
  final void Function(int from, int to) onMove;

  /// Sets done today, or for an untouched exercise what it was last time,
  /// greyed so it doesn't read as done.
  String _line(WorkoutItem item) {
    if (item.sets.isNotEmpty) return compactLine(item.sets);
    final last = log.historyOf(item.exercise.id, limit: 1);
    return last.isEmpty
        ? 'Not started'
        : 'Last time ${compactLine(last.first.sets)}';
  }

  void _menu(BuildContext context, int i) {
    final name = workout.items[i].exercise.name;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(name, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 56,
                  title: const Text('Swap for another exercise'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.of(context).pop();
                    onSwap(i);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 56,
                  title: Text(
                    workout.items[i].sets.isEmpty
                        ? 'Remove from this workout'
                        : 'Remove it and its '
                              '${plural(workout.items[i].sets.length, 'set')}',
                    style: const TextStyle(color: AppColors.seal),
                  ),
                  onTap: () {
                    Navigator.of(context).pop();
                    onRemove(i);
                  },
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.inkSoft,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// One exercise: tap to log it, drag the handle (or hold the row) to move
  /// it.
  Widget _row(BuildContext context, int i) {
    final theme = Theme.of(context);
    final item = workout.items[i];
    return ReorderableDelayedDragStartListener(
      key: ValueKey(item.exercise.id),
      index: i,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: NightColors.rule)),
        ),
        child: Row(
          children: [
            Expanded(
              child: PressFill(
                onTap: () => onOpen(i),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 64),
                  padding: const EdgeInsets.fromLTRB(24, 10, 0, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.exercise.name,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              _line(item),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: item.sets.isEmpty
                                    ? AppColors.inkMuted
                                    : AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (item.sets.isNotEmpty)
                        const Icon(
                          Icons.check,
                          size: 20,
                          color: AppColors.teal,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              onPressed: () => _menu(context, i),
              tooltip: 'More for ${item.exercise.name}',
              icon: const Icon(Icons.more_vert),
            ),
            // Screen readers move rows with the list's own actions.
            ReorderableDragStartListener(
              index: i,
              child: const SizedBox.square(
                dimension: 48,
                child: Icon(Icons.drag_handle, color: AppColors.inkMuted),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = workout.current;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TopBar(
          workout: workout,
          now: now,
          leading: Icons.arrow_back,
          leadingLabel: 'Back to the exercise',
          onLeading: onBack,
          title: '${workout.name} so far',
          onFinish: onFinish,
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
            buildDefaultDragHandles: false,
            header: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'LBS × REPS',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.inkMuted,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            footer: Padding(
              padding: const EdgeInsets.only(left: 24),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onAdd,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 56),
                    padding: EdgeInsets.zero,
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add exercise'),
                ),
              ),
            ),
            // The row being carried lifts onto the card colour.
            proxyDecorator: (child, _, _) =>
                Material(color: NightColors.card, child: child),
            onReorderStart: (_) => HapticFeedback.selectionClick(),
            onReorderItem: onMove,
            itemCount: workout.items.length,
            itemBuilder: (context, i) => _row(context, i),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: FilledButton(
            onPressed: onBack,
            child: Text(
              current == null ? 'Back' : 'Back to ${current.exercise.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}

class _DoneView extends StatelessWidget {
  const _DoneView({
    super.key,
    required this.workout,
    required this.now,
    required this.saving,
    required this.onBack,
    required this.onSave,
  });

  final ActiveWorkout workout;
  final DateTime now;
  final bool saving;
  final VoidCallback onBack, onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = [
      for (final i in workout.items)
        if (i.sets.isNotEmpty) i,
    ];
    final sets = workout.setCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              onPressed: onBack,
              tooltip: 'Back to the workout',
              icon: const Icon(Icons.arrow_back, color: AppColors.ink),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            children: [
              Text(
                '${workout.name} · ${dayDate(workout.startedAt)}',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  plural(sets, 'set'),
                  style: theme.textTheme.displayLarge,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                sets == 0
                    ? 'Nothing logged, so there is nothing to save.'
                    : '${plural(done.length, 'exercise')} · '
                          '${duration(workout.startedAt, now)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 20),
              for (final item in done)
                ExerciseSetRows(name: item.exercise.name, sets: item.sets),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: FilledButton(
            onPressed: saving ? null : onSave,
            child: AnimatedSwitcher(
              duration: Motion.fast,
              child: saving
                  ? const SizedBox.square(
                      key: ValueKey('saving'),
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      sets == 0 ? 'Close workout' : 'Save workout',
                      key: const ValueKey('label'),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
