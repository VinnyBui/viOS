import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../data/fitness_providers.dart';
import '../domain/catalog.dart';
import '../domain/fitness.dart';
import 'fitness_widgets.dart';

/// The groups [e] trains: its primary muscles, the user's own if they set
/// any. With no catalogue yet, only the user's own muscles count.
List<Muscle> musclesOf(FitnessLog log, ExerciseCatalog? catalog, Exercise e) {
  if (catalog != null) return log.primaryMuscles(e, catalog);
  return [for (final id in e.muscles) ?Muscle.byId(id)];
}

/// "Lats, Traps": labels, in the order given.
String muscleLabels(Iterable<Muscle> muscles) =>
    muscles.map((m) => m.label).join(', ');

/// "last Tue" within a week, otherwise "last Mon 30 Nov".
String lastLabel(DateTime done, DateTime now) {
  final days = dateOnly(now).difference(dateOnly(done)).inDays;
  if (days <= 0) return 'done today';
  return days <= 6 ? 'last ${weekday(done)}' : 'last ${dayDate(done)}';
}

/// The soft second line of an exercise row: "Lats · Cable", with "· last
/// Tue" on the user's own. Empty when there is nothing to say.
String exerciseDetail({
  required FitnessLog log,
  required ExerciseCatalog? catalog,
  required Exercise exercise,
  required DateTime now,
  bool withLast = true,
  bool withMuscles = true,
}) {
  final linked = exercise.catalogId == null
      ? null
      : catalog?.byId(exercise.catalogId!);
  final done = withLast ? log.lastDone(exercise.id) : null;
  return [
    if (withMuscles) muscleLabels(musclesOf(log, catalog, exercise)),
    linked?.equipmentLabel ?? '',
    if (done != null) lastLabel(done, now),
  ].where((s) => s.isNotEmpty).join(' · ');
}

/// The soft second line of a library row: "Lats · Cable".
String catalogDetail(CatalogExercise c) => [
  muscleLabels(c.primary),
  c.equipmentLabel ?? '',
].where((s) => s.isNotEmpty).join(' · ');

/// A row of the exercise lists: an 8px column holding a dot when the
/// exercise is the user's own, then the name over a soft second line.
class ExerciseListRow extends StatelessWidget {
  const ExerciseListRow({
    super.key,
    required this.name,
    required this.detail,
    required this.onTap,
    this.own = false,
    this.lead = true,
    this.detailSpan,
    this.trailing,
    this.color = NightColors.card,
  });

  final String name, detail;

  /// Marks the user's own with a dot; [lead] false drops the dot's column.
  final bool own, lead;

  /// The second line when it needs more than [detail]'s one style; [detail]
  /// is still what a screen reader hears.
  final InlineSpan? detailSpan;

  /// Null while the row can't open yet: it isn't a button then.
  final VoidCallback? onTap;
  final Widget? trailing;

  /// What the row sits on, so its pressed highlight matches.
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: onTap != null,
      label: [name, if (detail.isNotEmpty) detail].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: color,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: NightColors.rule)),
            ),
            child: Row(
              children: [
                if (lead) ...[
                  SizedBox(
                    width: 8,
                    child: own
                        ? Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.ink,
                              shape: BoxShape.circle,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (detailSpan case final span?)
                        Text.rich(span, style: theme.textTheme.bodySmall)
                      else if (detail.isNotEmpty)
                        Text(detail, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                if (trailing case final t?) ...[const SizedBox(width: 8), t],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const catalogErrorMessage = "Couldn't load the exercise library. Try again.";

/// Stands in for what needs the exercise library while there is none: a quiet
/// spinner while it loads, and what happened with a Retry if it couldn't.
class CatalogPending extends ConsumerWidget {
  const CatalogPending({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(24, 16, 24, 0),
  });

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(exerciseCatalogProvider);
    final failed = state.hasError && !state.isLoading;
    return Padding(
      padding: padding,
      child: failed
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.error_outline,
                        color: AppColors.seal,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        catalogErrorMessage,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: AppColors.seal),
                      ),
                    ),
                  ],
                ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => ref.invalidate(exerciseCatalogProvider),
                  child: const Text('Retry'),
                ),
              ],
            )
          : Semantics(
              label: 'Loading the exercise library',
              excludeSemantics: true,
              child: const Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
            ),
    );
  }
}

/// Gives [child], which can be smaller to look at, a 48dp box to hit, so a
/// slim chip is still easy to tap. The child needn't handle taps itself.
class TapTarget extends StatelessWidget {
  const TapTarget({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      child: Center(widthFactor: 1, child: child),
    ),
  );
}

/// Leaves a pushed fitness screen for where it was opened from, or for
/// [fallback] when it was opened cold.
void leave(BuildContext context, String fallback) =>
    context.canPop() ? context.pop() : context.go(fallback);

/// A screen's top bar: a back arrow on the 48px target, nothing else.
class BackBar extends StatelessWidget {
  const BackBar({super.key, required this.onBack, this.tooltip = 'Back'});

  final VoidCallback onBack;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
    child: Align(
      alignment: Alignment.centerLeft,
      child: IconButton(
        onPressed: onBack,
        tooltip: tooltip,
        icon: const Icon(Icons.arrow_back, color: AppColors.ink),
      ),
    ),
  );
}

/// "12 of 30 matched".
String matchedLine(FitnessLog log) {
  final total = log.exercises.length;
  return '${total - log.unmatched.length} of $total matched';
}

/// A modal sheet in the app's style: night card, drag handle, 24px sides.
Future<T?> showNightSheet<T>(BuildContext context, WidgetBuilder builder) =>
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
          child: SingleChildScrollView(child: builder(context)),
        ),
      ),
    );

/// A one-line note in a snackbar, the way the other fitness screens say what
/// went wrong.
void sayFailure(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
