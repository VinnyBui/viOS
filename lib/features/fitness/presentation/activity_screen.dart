import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../data/fitness_providers.dart';
import '../domain/fitness.dart';
import '../domain/fitness_repository.dart';
import 'fitness_widgets.dart';

/// One past workout, every set, and Repeat. ⋮ renames or deletes it.
class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key, required this.workoutId});

  final String workoutId;

  Future<T?> _sheet<T>(BuildContext context, WidgetBuilder builder) =>
      showModalBottomSheet<T>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: NightColors.card,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              0,
              24,
              16 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: builder(context),
          ),
        ),
      );

  void _say(BuildContext context, String message) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _menu(BuildContext context, WidgetRef ref, Workout w) async {
    final choice = await _sheet<String>(context, (context) {
      final theme = Theme.of(context);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(w.name, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 56,
            leading: const Icon(Icons.edit_outlined, color: AppColors.ink),
            title: const Text('Rename'),
            onTap: () => Navigator.of(context).pop('rename'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 56,
            leading: const Icon(Icons.delete_outline, color: AppColors.seal),
            title: const Text(
              'Delete workout',
              style: TextStyle(color: AppColors.seal),
            ),
            onTap: () => Navigator.of(context).pop('delete'),
          ),
        ],
      );
    });
    if (!context.mounted) return;
    switch (choice) {
      case 'rename':
        await _rename(context, ref, w);
      case 'delete':
        await _delete(context, ref, w);
    }
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, Workout w) async {
    final name = await _sheet<String>(
      context,
      (context) => _RenameForm(name: w.name),
    );
    if (name == null || name == w.name || !context.mounted) return;
    try {
      await ref.read(fitnessLogProvider.notifier).rename(w.id, name);
    } on FitnessFailure catch (e) {
      if (context.mounted) _say(context, e.message);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Workout w) async {
    final sure = await _sheet<bool>(context, (context) {
      final theme = Theme.of(context);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Delete ${w.name}?', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            '${dayDate(w.startedAt)} and its '
            '${plural(w.setCount, 'set')} will be gone.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.seal,
              foregroundColor: NightColors.ground,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete workout'),
          ),
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.inkSoft,
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
        ],
      );
    });
    if (sure != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      await ref.read(fitnessLogProvider.notifier).delete(w.id);
      router.go(Routes.fitness);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Deleted ${w.name}')));
    } on FitnessFailure catch (e) {
      if (context.mounted) _say(context, e.message);
    }
  }

  /// The top padding that centres one line of [style] on the 48px tile.
  static double _centreOnTile(BuildContext context, TextStyle style) {
    final line = MediaQuery.textScalerOf(context)
        .scale((style.fontSize ?? 24) * (style.height ?? 1.2));
    return ((48 - line) / 2).clamp(0, 48).toDouble();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final log = ref.watch(fitnessLogProvider).value ?? FitnessLog.empty;
    final workout = log.session(workoutId);
    final active = ref.watch(workoutProvider);

    final back = Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: IconButton(
          onPressed: () => context.go(Routes.fitness),
          tooltip: 'Back to activities',
          icon: const Icon(Icons.arrow_back, color: AppColors.ink),
        ),
      ),
    );

    if (workout == null) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              back,
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  "This workout isn't on this phone.",
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final end = workout.finishedAt;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: back),
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 4, 4, 0),
                  child: IconButton(
                    onPressed: () => _menu(context, ref, workout),
                    tooltip: 'More for ${workout.name}',
                    icon: const Icon(Icons.more_vert, color: AppColors.ink),
                  ),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
                children: [
                  // Exercise rows run edge to edge so their pressed highlight
                  // does too; the rest sits in the 24dp gutter.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            WorkoutTile(
                              colour: workoutColour(log, workout.name),
                              size: 48,
                              radius: 14,
                              glyph: 24,
                            ),
                            const SizedBox(width: 16),
                            // The first line sits centred on the tile; a long name
                            // wraps on down from there.
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  top: _centreOnTile(
                                    context,
                                    theme.textTheme.headlineMedium!,
                                  ),
                                ),
                                child: Text(
                                  workout.name,
                                  style: theme.textTheme.headlineMedium,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${dayDate(workout.startedAt)} · '
                          '${clockTime(workout.startedAt)} – ${clockTime(end)}',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 32,
                          runSpacing: 12,
                          children: [
                            Stat(
                              label: 'Time',
                              value: shortLength(workout.length),
                            ),
                            Stat(label: 'Sets', value: '${workout.setCount}'),
                            Stat(
                              label: 'Exercises',
                              value: '${workout.exercises.length}',
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                  for (final (i, e) in workout.exercises.indexed)
                    ExerciseDisclosure(
                      name: log.exercise(e.exerciseId)?.name ?? 'Exercise',
                      sets: e.sets,
                      first: i == 0,
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: FilledButton(
                onPressed: () {
                  if (active != null) {
                    // One workout at a time: go back to the open one.
                    context.go(Routes.workout);
                    return;
                  }
                  HapticFeedback.selectionClick();
                  ref.read(workoutProvider.notifier).repeat(workout, log);
                  context.go(Routes.workout);
                },
                child: Text(
                  active == null
                      ? 'Repeat this workout'
                      : 'Back to ${active.name}',
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RenameForm extends StatefulWidget {
  const _RenameForm({required this.name});

  final String name;

  @override
  State<_RenameForm> createState() => _RenameFormState();
}

class _RenameFormState extends State<_RenameForm> {
  late final _field = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _save() {
    final name = _field.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Rename', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 16),
        TextField(
          controller: _field,
          autofocus: true,
          maxLength: maxWorkoutName,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
          decoration: const InputDecoration(
            labelText: 'Workout name',
            counterText: '',
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _field.text.trim().isEmpty ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
