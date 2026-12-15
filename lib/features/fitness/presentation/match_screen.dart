import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../data/fitness_providers.dart';
import '../domain/catalog.dart';
import '../domain/fitness.dart';
import '../domain/fitness_repository.dart';
import 'exercise_picker.dart';
import 'fitness_widgets.dart';
import 'library_widgets.dart';
import 'tag_sheet.dart';

/// "Lat pulldown and Wide lat pulldown become Wide-Grip Lat Pulldown. Their
/// 48 sets join one history."
String mergeSentence(
  FitnessLog log,
  Exercise a,
  Exercise b,
  CatalogExercise c,
) {
  final sets = log.usage(a.id).sets + log.usage(b.id).sets;
  return '${a.name} and ${b.name} become ${c.name}. '
      'Their ${plural(sets, 'set')} join one history.';
}

/// Runs [action], saying a failure in a snackbar instead of throwing.
Future<void> runGuarded(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
  } on FitnessFailure catch (f) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(f.message)));
  }
}

Future<void> linkExercise(
  BuildContext context,
  WidgetRef ref,
  Exercise e,
  CatalogExercise c,
) => runGuarded(
  context,
  () => ref.read(fitnessLogProvider.notifier).link(e.id, c.id, c.name),
);

Future<bool?> _confirmMergeInto(
  BuildContext context,
  FitnessLog log,
  Exercise a,
  Exercise b,
) => _mergeSheet(
  context,
  '${a.name} becomes ${b.name}. '
  'Their ${plural(log.usage(a.id).sets + log.usage(b.id).sets, 'set')} '
  'join one history.',
);

Future<bool?> _confirmMerge(
  BuildContext context,
  FitnessLog log,
  Exercise a,
  Exercise b,
  CatalogExercise c,
) => _mergeSheet(context, mergeSentence(log, a, b, c));

Future<bool?> _mergeSheet(BuildContext context, String sentence) =>
    showNightSheet<bool>(context, (context) {
      final theme = Theme.of(context);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Merge exercises?', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            sentence,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.inkSoft,
            ),
          ),
          Text('This can’t be undone.', style: theme.textTheme.bodySmall),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Merge'),
          ),
          const SizedBox(height: 4),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
        ],
      );
    });

/// Opens the library to pick what [e] is, and links it, asking first when
/// that would merge it with another of the user's exercises.
Future<void> pickAndLink(
  BuildContext context,
  WidgetRef ref, {
  required FitnessLog log,
  required ExerciseCatalog catalog,
  required Exercise e,
  required DateTime now,
}) async {
  final picked = await pickExercise(
    context,
    log: log,
    catalog: catalog,
    workoutName: '',
    skip: {e.id},
    title: 'Pick a match',
    libraryOnly: true,
    initialQuery: e.name,
    now: now,
  );
  if (picked == null || !context.mounted) return;
  if (picked.catalogId == null) {
    final into = log.exercise(picked.id);
    if (into == null) return;
    final sure = await _confirmMergeInto(context, log, e, into);
    if (sure != true || !context.mounted) return;
    await runGuarded(
      context,
      () => ref.read(fitnessLogProvider.notifier).merge(e.id, into.id),
    );
    return;
  }
  final id = picked.catalogId;
  if (id == null) return;
  final c = catalog.byId(id);
  if (c == null) return;
  final other = picked.id != e.id ? log.exercise(picked.id) : null;
  if (other != null) {
    final sure = await _confirmMerge(context, log, e, other, c);
    if (sure != true || !context.mounted) return;
  }
  if (context.mounted) await linkExercise(context, ref, e, c);
}

/// Every exercise the user has, to match to the library. To do lists the
/// ones neither matched nor marked custom, most used first; Done keeps the
/// rest so a wrong pick can be changed.
class MatchScreen extends ConsumerWidget {
  const MatchScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final log = ref.watch(fitnessLogProvider).value ?? FitnessLog.empty;
    final catalog = ref.watch(exerciseCatalogProvider).value;
    final now = ref.watch(fitnessClockProvider)();
    final todo = log.unmatched;
    final done = [
      for (final e in log.exercises)
        if (e.catalogId != null || e.custom) e,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BackBar(
                onBack: () => leave(context, Routes.fitness),
                tooltip: 'Back',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Match exercises',
                        style: theme.textTheme.headlineLarge,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      matchedLine(log),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: NightColors.note,
                        fontFeatures: AppFonts.tabular,
                      ),
                    ),
                  ],
                ),
              ),
              if (catalog == null)
                Expanded(child: ListView(children: const [CatalogPending()]))
              else ...[
                TabBar(
                  tabs: [
                    Tab(text: 'To do ${todo.length}'),
                    Tab(text: 'Done ${done.length}'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _List(
                        log: log,
                        catalog: catalog,
                        now: now,
                        exercises: todo,
                        empty: log.exercises.isEmpty
                            ? 'No exercises yet.'
                            : 'Everything is matched.',
                      ),
                      _List(
                        log: log,
                        catalog: catalog,
                        now: now,
                        exercises: done,
                        empty: 'Nothing matched yet.',
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum _Choice { accept, another, custom }

class _List extends ConsumerStatefulWidget {
  const _List({
    required this.log,
    required this.catalog,
    required this.now,
    required this.exercises,
    required this.empty,
  });

  final FitnessLog log;
  final ExerciseCatalog catalog;
  final DateTime now;
  final List<Exercise> exercises;
  final String empty;

  @override
  ConsumerState<_List> createState() => _ListState();
}

class _ListState extends ConsumerState<_List> {
  FitnessLog get log => widget.log;
  ExerciseCatalog get catalog => widget.catalog;
  DateTime get now => widget.now;
  List<Exercise> get exercises => widget.exercises;
  String get empty => widget.empty;

  /// Exercises whose check is mid-link, so a second tap can't repeat it.
  final _linking = <String>{};

  Future<void> _accept(Exercise e, CatalogExercise c) async {
    if (!_linking.add(e.id)) return;
    setState(() {});
    try {
      await linkExercise(context, ref, e, c);
    } finally {
      if (mounted) setState(() => _linking.remove(e.id));
    }
  }

  Future<void> _open(BuildContext context, WidgetRef ref, Exercise e) async {
    final matched = e.catalogId == null ? null : catalog.byId(e.catalogId!);
    final suggestion = e.catalogId == null && !e.custom
        ? catalog.suggest(e.name)?.exercise
        : null;
    final merge = suggestion == null
        ? null
        : log.mergeTarget(e.id, suggestion.id, suggestion.name);
    final choice = await showNightSheet<_Choice>(
      context,
      (context) => _Choices(
        log: log,
        exercise: e,
        shown: matched ?? suggestion,
        matched: matched != null,
        custom: e.custom,
        merge: merge,
      ),
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case _Choice.accept:
        await linkExercise(context, ref, e, suggestion!);
      case _Choice.another:
        await pickAndLink(
          context,
          ref,
          log: log,
          catalog: catalog,
          e: e,
          now: now,
        );
      case _Choice.custom:
        final nameField = TextEditingController(text: e.name);
        final tags = await showTagSheet(
          context,
          name: e.name,
          initial: e.muscles,
          parts: log.partsOf(e, catalog),
          nameField: nameField,
        );
        final name = nameField.text;
        if (tags == null || !context.mounted) return;
        await runGuarded(
          context,
          () => ref
              .read(fitnessLogProvider.notifier)
              .markCustom(e.id, tags.muscles, parts: tags.parts, name: name),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (exercises.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        children: [
          Text(
            empty,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.inkSoft,
            ),
          ),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 32),
      itemCount: exercises.length,
      itemBuilder: (context, i) {
        final e = exercises[i];
        final matched = e.catalogId == null ? null : catalog.byId(e.catalogId!);
        final isDone = e.catalogId != null || e.custom;
        final suggestion = isDone ? null : catalog.suggest(e.name)?.exercise;
        // Several equally close entries: don't let one tap pick for them.
        final tied = suggestion != null && catalog.suggestionIsTied(e.name);
        final merge = suggestion == null
            ? null
            : log.mergeTarget(e.id, suggestion.id, suggestion.name);

        final String detail;
        InlineSpan? span;
        if (isDone) {
          detail = matched != null
              ? '→ ${matched.name}'
              : e.catalogId != null
              ? '→ ${e.name}'
              : [
                  'Custom',
                  if (musclesOf(log, catalog, e).isNotEmpty)
                    muscleLabels(musclesOf(log, catalog, e)),
                ].join(' · ');
        } else if (suggestion != null) {
          final head =
              '→ ${suggestion.name} · ${muscleLabels(suggestion.primary)}';
          detail = merge == null ? head : '$head · merges with yours';
          if (merge != null) {
            span = TextSpan(
              children: [
                TextSpan(text: '$head · '),
                TextSpan(
                  text: 'merges with yours',
                  style: TextStyle(color: AppColors.ink),
                ),
              ],
            );
          }
        } else {
          detail = 'No match found';
        }

        return ExerciseListRow(
          key: ValueKey('match-${e.id}'),
          color: NightColors.ground,
          name: e.name,
          lead: false,
          detail: detail,
          detailSpan: span,
          onTap: () => _open(context, ref, e),
          trailing: !isDone && suggestion != null && merge == null && !tied
              ? IconButton(
                  tooltip: 'Accept ${suggestion.name} for ${e.name}',
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                  onPressed: _linking.contains(e.id)
                      ? null
                      : () => _accept(e, suggestion),
                  icon: const Icon(Icons.check, color: AppColors.ink),
                )
              : const Icon(Icons.chevron_right, color: AppColors.inkSoft),
        );
      },
    );
  }
}

/// What can be done with one exercise: take the suggestion, pick another, or
/// call it the user's own.
class _Choices extends StatelessWidget {
  const _Choices({
    required this.log,
    required this.exercise,
    required this.shown,
    required this.matched,
    required this.custom,
    required this.merge,
  });

  final FitnessLog log;
  final Exercise exercise;

  /// The library exercise to show: the match, or the suggestion.
  final CatalogExercise? shown;

  /// [shown] is already the match, not a suggestion.
  final bool matched;
  final bool custom;
  final Exercise? merge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final used = log.usage(exercise.id);
    final c = shown;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(exercise.name, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 2),
        Text(
          '${plural(used.workouts, 'workout')} · ${plural(used.sets, 'set')}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        if (c != null) ...[
          SectionLabel(matched ? 'Matched to' : 'Suggested'),
          const SizedBox(height: 8),
          Text(
            c.name,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(catalogDetail(c), style: theme.textTheme.bodySmall),
        ] else if (custom)
          Text('Marked as your own.', style: theme.textTheme.bodyMedium)
        else
          Text(
            'No match found in the library.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.inkSoft,
            ),
          ),
        if (!matched && c != null && merge != null) ...[
          const SizedBox(height: 12),
          Text(
            mergeSentence(log, exercise, merge!, c),
            style: theme.textTheme.bodyMedium,
          ),
          Text('This can’t be undone.', style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: 24),
        if (!matched && c != null) ...[
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_Choice.accept),
            child: Text(merge == null ? 'Accept' : 'Merge'),
          ),
          const SizedBox(height: 4),
        ],
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => Navigator.of(context).pop(_Choice.another),
          child: const Text('Pick another'),
        ),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => Navigator.of(context).pop(_Choice.custom),
          child: const Text('Mark as custom'),
        ),
      ],
    );
  }
}
