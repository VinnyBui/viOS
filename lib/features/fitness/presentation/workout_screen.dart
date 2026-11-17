import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../data/fitness_providers.dart';
import '../domain/active_workout.dart';
import '../domain/fitness.dart';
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

  List<Exercise> _known(ActiveWorkout w) {
    final ids = <String>{};
    return [
      for (final e in [..._log.byRecent(), ...w.exercises])
        if (ids.add(e.id)) e,
    ];
  }

  Future<void> _addExercise(ActiveWorkout w) async {
    final picked = await pickExercise(
      context,
      known: _known(w),
      skip: {for (final e in w.exercises) e.id},
    );
    if (picked == null) return;
    _change((w) => w.add(picked, _log));
    _show(_Mode.log);
  }

  Future<void> _swap(ActiveWorkout w, int i) async {
    final picked = await pickExercise(
      context,
      known: _known(w),
      skip: {for (final e in w.exercises) e.id},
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

  Future<void> _finish() async {
    setState(() => _saving = true);
    await _ctrl.finish();
    if (mounted) context.go(Routes.fitness);
  }

  @override
  Widget build(BuildContext context) {
    final workout = ref.watch(workoutProvider);
    ref.watch(fitnessLogProvider);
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
                onDeleteSet: (i) {
                  setState(() => _editing = null);
                  _change((w) => w.deleteSet(i));
                },
                onWeightStep: (by) => _change((w) => w.stepWeight(by)),
                onRepsStep: (by) => _change((w) => w.stepReps(by)),
                onTypeWeight: () => _typeWeight(workout.current?.weight ?? 0),
                onLog: _logSet,
              ),
              _Mode.list => _ListView(
                key: const ValueKey(_Mode.list),
                workout: workout,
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
          DayTile(workout.dayType, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title ?? workout.dayType.label,
                  style: theme.textTheme.titleLarge,
                ),
                Text(
                  '${dayDate(workout.startedAt)} · '
                  '${duration(workout.startedAt, now)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (onFinish case final finish?)
            OutlinedButton(
              onPressed: finish,
              style: OutlinedButton.styleFrom(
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
                const SizedBox(height: 8),
                Text(
                  'Add the first one and its last sessions show here.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.inkSoft,
                  ),
                ),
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
    final i = workout.index;
    final count = workout.items.length;

    final body = <Widget>[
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
              child: InkWell(
                onTap: onList,
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(height: 48, child: _Progress(workout: workout)),
              ),
            ),
          ),
          IconButton(
            onPressed: i < count - 1 ? () => onGo(i + 1) : null,
            tooltip: 'Next exercise',
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Text(item.exercise.name, style: theme.textTheme.headlineMedium),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerRight,
        child: _Pill(icon: Icons.add, label: 'Add exercise', onTap: onAdd),
      ),
      const SizedBox(height: 16),
      const SectionLabel('Last sessions'),
      const SizedBox(height: 4),
      if (history.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'First time. Nothing to compare yet.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.inkMuted,
            ),
          ),
        ),
      for (final h in history) _HistoryRow(session: h),
      const SizedBox(height: 20),
      const SectionLabel('Today'),
      const SizedBox(height: 4),
      if (item.sets.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'No sets yet',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.inkMuted,
            ),
          ),
        ),
      for (final (k, s) in item.sets.indexed)
        _SetRow(
          number: k + 1,
          set: s,
          editing: editing == k,
          onTap: () => onPickSet(k),
          onDelete: () => onDeleteSet(k),
        ),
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
                unit: 'lb',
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
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...body, ...controls(0)],
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            top,
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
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

/// A bar per exercise: ink for this one, red for ones with sets, then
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
                        ? workout.dayType.color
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

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NightColors.card,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: AppColors.ink),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.session});

  final PastSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sets = session.sets;
    final same = sets.every((s) => s.weight == sets.first.weight);
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              shortDate(session.date),
              style: theme.textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: Text.rich(
              same
                  ? TextSpan(
                      children: [
                        TextSpan(
                          text: formatWeight(sets.first.weight),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(
                          text: '   ${sets.map((s) => s.reps).join(' · ')}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    )
                  : TextSpan(
                      text: notesLine(sets),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.inkSoft,
                      ),
                    ),
            ),
          ),
        ],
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
    return AnimatedContainer(
      duration: Motion.fast,
      decoration: BoxDecoration(
        color: editing ? NightColors.card : null,
        borderRadius: BorderRadius.circular(editing ? 12 : 0),
        border: editing
            ? null
            : const Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              selected: editing,
              label:
                  'Set $number, ${formatWeight(set.weight)} pounds, '
                  '${set.reps} reps. ${editing ? 'Being changed' : 'Tap to change'}',
              excludeSemantics: true,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: EdgeInsets.only(left: editing ? 12 : 0),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 52,
                        child: Text(
                          'Set $number',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${formatWeight(set.weight)} × ${set.reps}',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (editing)
            IconButton(
              onPressed: onDelete,
              tooltip: 'Delete set $number',
              icon: const Icon(Icons.delete_outline, color: AppColors.seal),
            )
          else
            const SizedBox(
              width: 48,
              child: Icon(Icons.check, size: 20, color: AppColors.teal),
            ),
        ],
      ),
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
                    Text('lb', style: theme.textTheme.titleMedium),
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
    required this.now,
    required this.onBack,
    required this.onFinish,
    required this.onOpen,
    required this.onAdd,
    required this.onSwap,
    required this.onRemove,
  });

  final ActiveWorkout workout;
  final DateTime now;
  final VoidCallback onBack, onFinish, onAdd;
  final ValueChanged<int> onOpen, onSwap, onRemove;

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
          title: '${workout.dayType.label} so far',
          onFinish: onFinish,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 12, 12, 12),
            children: [
              for (final (i, item) in workout.items.indexed)
                Container(
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: NightColors.rule)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => onOpen(i),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 64),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.exercise.name,
                                        style: theme.textTheme.bodyLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w500,
                                            ),
                                      ),
                                      Text(
                                        item.sets.isEmpty
                                            ? 'Not started'
                                            : notesLine(item.sets),
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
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
                    ],
                  ),
                ),
              Align(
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
            ],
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
              Row(
                children: [
                  DayTile(workout.dayType, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${workout.dayType.label} · ${dayDate(workout.startedAt)}',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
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
                  color: NightColors.note,
                ),
              ),
              const SizedBox(height: 20),
              for (final item in done)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: NightColors.rule)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.exercise.name,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        notesLine(item.sets),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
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
