import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../data/fitness_providers.dart';
import '../domain/catalog.dart';
import '../domain/fitness.dart';
import 'body_figure.dart';
import 'fitness_widgets.dart';
import 'library_widgets.dart';
import 'match_screen.dart';
import 'tag_sheet.dart';

/// Every library exercise and the user's custom ones, by body group,
/// searchable, with a way to change the muscles and part of each.
class ExercisesScreen extends ConsumerStatefulWidget {
  const ExercisesScreen({super.key});

  /// Where a library entry the user hasn't done yet gets its id from: it has
  /// no row until they retag it.
  static const libraryPrefix = 'library:';

  /// What the screen lists: each library entry (the user's linked exercise
  /// standing in for it, with their muscles), then their exercises outside
  /// the library: custom, not matched yet, or a link the library dropped.
  /// Without the library, just theirs.
  static List<Exercise> entries(FitnessLog log, ExerciseCatalog? catalog) {
    if (catalog == null) return [...log.exercises];
    final linked = {
      for (final e in log.exercises)
        if (e.catalogId != null) e.catalogId!: e,
    };
    // One of theirs called the same stands in for the entry, so the name isn't
    // listed twice and can still be matched.
    final named = {
      for (final e in log.exercises)
        if (e.catalogId == null) nameKey(e.name),
    };
    return [
      for (final c in catalog.all)
        if (linked[c.id] case final mine?)
          mine
        else if (!named.contains(nameKey(c.name)))
          Exercise(id: '$libraryPrefix${c.id}', name: c.name, catalogId: c.id),
      for (final e in log.exercises)
        if (e.catalogId == null || catalog.byId(e.catalogId!) == null) e,
    ];
  }

  /// The second line of a row.
  static String detail(FitnessLog log, ExerciseCatalog? catalog, Exercise e) {
    final muscles = muscleLabels(musclesOf(log, catalog, e));
    if (e.catalogId != null) {
      final linked = catalog?.byId(e.catalogId!);
      return [
        muscles,
        ?linked?.equipmentLabel,
        if (e.muscles.isNotEmpty) 'your muscles',
      ].where((s) => s.isNotEmpty).join(' · ');
    }
    if (e.custom) {
      return muscles.isEmpty ? 'No body parts' : '$muscles · custom';
    }
    return 'Not matched yet';
  }

  @override
  ConsumerState<ExercisesScreen> createState() => _ExercisesScreenState();
}

class _ExercisesScreenState extends ConsumerState<ExercisesScreen> {
  final _query = TextEditingController();

  /// The search inside the open muscle or part.
  final _subQuery = TextEditingController();

  /// Which exercises show; carries into a group.
  _Filter _filter = _Filter.all;

  /// The open group; none on the tiles.
  BodyGroup? _group;

  /// The open muscle or part inside [_group]; none on its tiles.
  _Sub? _sub;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    _subQuery.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    _subQuery.dispose();
    super.dispose();
  }

  Future<void> _open(
    FitnessLog log,
    ExerciseCatalog catalog,
    Exercise e,
    DateTime now,
  ) async {
    final choice = await showNightSheet<_Edit>(
      context,
      (context) =>
          _ExerciseSheet(log: log, catalog: catalog, exercise: e, now: now),
    );
    if (choice == null || !mounted) return;
    final notifier = ref.read(fitnessLogProvider.notifier);
    // One not matched yet but named like a library entry reads as that entry,
    // as it does in the picker.
    final named = e.catalogId == null && !e.custom && e.muscles.isEmpty
        ? catalog.byName(e.name)
        : null;
    final parts = log.partsOf(
      named == null ? e : e.copyWith(catalogId: named.id),
      catalog,
    );
    switch (choice) {
      case _Edit.muscles:
        final linked = e.catalogId == null ? null : catalog.byId(e.catalogId!);
        final current = musclesOf(log, catalog, e);
        final picked = await showTagSheet(
          context,
          name: e.name,
          initial: [for (final m in current) m.id],
          parts: parts,
          fix: linked != null,
          note: linked == null ? null : _libraryNote(linked),
          cancel: linked == null,
        );
        if (picked == null || !mounted) return;
        // Saving the library's own muscles and part is no override: clear one
        // that's there, otherwise leave the exercise as it is.
        final save = linked != null && _isLibrarys(picked, linked)
            ? noTags
            : picked;
        if (setEquals(save.muscles.toSet(), e.muscles.toSet()) &&
            setEquals(save.parts.toSet(), e.parts.toSet())) {
          return;
        }
        // A library entry the user hasn't done yet has no row to change.
        final fresh = log.exercise(e.id) == null && linked != null;
        await runGuarded(
          context,
          () => fresh
              ? notifier.tagLibrary(
                  linked.id,
                  linked.name,
                  save.muscles,
                  parts: save.parts,
                )
              : notifier.setMuscles(e.id, save.muscles, parts: save.parts),
        );
      case _Edit.match:
        await pickAndLink(
          context,
          ref,
          log: log,
          catalog: catalog,
          e: e,
          now: now,
        );
      case _Edit.rename:
        final name = await askExerciseName(context, e.name);
        if (name == null || name == e.name || !mounted) return;
        await runGuarded(context, () => notifier.renameExercise(e.id, name));
      case _Edit.custom:
        final nameField = TextEditingController(text: e.name);
        final picked = await showTagSheet(
          context,
          name: e.name,
          initial: [for (final m in musclesOf(log, catalog, e)) m.id],
          parts: parts,
          nameField: nameField,
        );
        final name = nameField.text;
        if (picked == null || !mounted) return;
        await runGuarded(
          context,
          () => notifier.markCustom(
            e.id,
            picked.muscles,
            parts: picked.parts,
            name: name,
          ),
        );
    }
  }

  /// "Library: Chest · Mid".
  String _libraryNote(CatalogExercise c) {
    final part = c.part;
    final muscles = [
      for (final m in c.primary)
        part?.muscle == m ? '${m.label} · ${part!.label}' : m.label,
    ];
    return 'Library: ${muscles.join(', ')}';
  }

  bool _isLibrarys(MuscleTags tags, CatalogExercise c) {
    final part = c.part;
    return setEquals(tags.muscles.toSet(), {for (final m in c.primary) m.id}) &&
        setEquals(tags.parts.toSet(), {
          if (part != null && c.primary.contains(part.muscle)) part.id,
        });
  }

  @override
  Widget build(BuildContext context) {
    final log = ref.watch(fitnessLogProvider).value ?? FitnessLog.empty;
    final catalog = ref.watch(exerciseCatalogProvider).value;
    final now = ref.watch(fitnessClockProvider)();
    final sorted = ExercisesScreen.entries(log, catalog)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final shown = [
      for (final e in sorted)
        if (_filter.admits(e)) e,
    ];
    // Without the library nothing can be grouped yet.
    final groups = {
      if (catalog != null)
        for (final e in sorted) e.id: log.groupsOf(e, catalog),
    };
    List<Exercise> inGroup(List<Exercise> from, BodyGroup g) => [
      for (final e in from)
        if (groups[e.id]?.contains(g) ?? false) e,
    ];
    Widget row(Exercise e) => ExerciseListRow(
      key: ValueKey('exercise-${e.id}'),
      color: NightColors.ground,
      name: e.name,
      lead: false,
      detail: ExercisesScreen.detail(log, catalog, e),
      onTap: catalog == null ? null : () => _open(log, catalog, e, now),
    );

    final group = catalog == null ? null : _group;
    final sub = group == null ? null : _sub;
    bool inSub(Exercise e, _Sub s) => s.part != null
        ? log.partsOf(e, catalog!).contains(s.part)
        : musclesOf(log, catalog, e).contains(s.muscle);
    return PopScope(
      canPop: group == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (sub != null) {
            _openSub(null);
          } else {
            setState(() => _group = null);
          }
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: group == null
              ? _overview(
                  log: log,
                  total: sorted.length,
                  loaded: catalog != null,
                  shown: shown,
                  groups: groups,
                  inGroup: inGroup,
                  row: row,
                )
              : sub != null
              ? _subList(
                  group,
                  sub,
                  all: [
                    for (final e in inGroup(sorted, group))
                      if (inSub(e, sub)) e,
                  ],
                  shown: [
                    for (final e in inGroup(shown, group))
                      if (inSub(e, sub)) e,
                  ],
                  row: row,
                )
              : _groupList(
                  group,
                  all: inGroup(sorted, group),
                  shown: inGroup(shown, group),
                  inSub: inSub,
                  row: row,
                ),
        ),
      ),
    );
  }

  Widget _overview({
    required FitnessLog log,
    required int total,
    required bool loaded,
    required List<Exercise> shown,
    required Map<String, Set<BodyGroup>> groups,
    required List<Exercise> Function(List<Exercise>, BodyGroup) inGroup,
    required Widget Function(Exercise) row,
  }) {
    final theme = Theme.of(context);
    final left = log.unmatched.length;
    final typed = _query.text.trim();
    final found = [
      for (final e in shown)
        if (ExerciseCatalog.matches(typed, e.name)) e,
    ];
    final loose = [
      for (final e in shown)
        if (groups[e.id]?.isEmpty ?? false) e,
    ];
    return ListView(
      key: const PageStorageKey('exercises'),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        BackBar(
          onBack: () => leave(context, Routes.fitnessProgress),
          tooltip: 'Back to progress',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('Exercises', style: theme.textTheme.headlineLarge),
              ),
              const SizedBox(height: 4),
              Text(
                left == 0
                    ? plural(total, 'exercise')
                    : '${plural(total, 'exercise')} · $left to match',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: NightColors.note,
                  fontFeatures: AppFonts.tabular,
                ),
              ),
              if (left > 0) ...[
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => context.push(Routes.fitnessMatch),
                  child: Text('Match ${plural(left, 'exercise')}'),
                ),
              ],
            ],
          ),
        ),
        if (total == 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Text(
              'No exercises yet. They appear here once you log a workout.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.inkSoft,
              ),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Search exercises',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          _chip(),
          const SizedBox(height: 16),
          if (!loaded)
            const CatalogPending(padding: EdgeInsets.fromLTRB(24, 4, 24, 12)),
          if (typed.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
              child: Text(
                found.isNotEmpty
                    ? plural(found.length, 'exercise')
                    : _filter != _Filter.all
                    ? 'No ${_filter.label.toLowerCase()} exercise matches. '
                          'Switch to All to search them all.'
                    : 'No exercise matches. Try another word.',
                style: theme.textTheme.bodySmall,
              ),
            ),
            for (final e in found) row(e),
          ] else if (!loaded)
            // The plain list stands in until the groups are known.
            for (final e in shown) row(e)
          else ...[
            BodyTileGrid([
              for (final g in BodyGroup.values)
                _groupTile(g, inGroup(shown, g).length),
            ]),
            if (loose.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 24, 24, 4),
                child: SectionLabel('No body part'),
              ),
              for (final e in loose) row(e),
            ],
          ],
        ],
      ],
    );
  }

  Widget _groupTile(BodyGroup g, int n) => BodyTile(
    art: BodyArt.group(g),
    name: g.label,
    color: NightColors.card,
    empty: n == 0,
    count: n == 0
        ? 'None'
        : _filter == _Filter.custom
        ? '$n custom'
        : plural(n, 'exercise'),
    onTap: () => setState(() {
      _group = g;
      _sub = null;
      _subQuery.clear();
    }),
  );

  /// A heading: back, the title with its count, and the body figure.
  List<Widget> _heading({
    required String title,
    required int count,
    required BodyArt art,
    required VoidCallback onBack,
    required String tooltip,
    Widget? search,
  }) {
    final theme = Theme.of(context);
    return [
      BackBar(onBack: onBack, tooltip: tooltip),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title, style: theme.textTheme.headlineLarge),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    plural(count, 'exercise'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: NightColors.note,
                      fontFeatures: AppFonts.tabular,
                    ),
                  ),
                ],
              ),
            ),
            if (fitsHeadingFigure(context)) ...[
              const SizedBox(width: 8),
              BodyFigure(art, width: 48, height: 72),
            ],
          ],
        ),
      ),
      ?search,
      _chip(),
      const SizedBox(height: 16),
    ];
  }

  /// When a list has nothing to show: why, and the way back to them all when
  /// the filter hid them.
  List<Widget> _empty(String name, {required int all}) {
    final theme = Theme.of(context);
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
        child: Text(
          all == 0
              ? 'No $name exercises yet.'
              : 'No ${_filter.label.toLowerCase()} $name exercises.',
          style: theme.textTheme.titleLarge,
        ),
      ),
      if (all > 0)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => setState(() => _filter = _Filter.all),
              child: Text('Show all $all'),
            ),
          ),
        ),
    ];
  }

  /// One group: its muscles (or chest and shoulder parts) as tiles, then the
  /// exercises in none of them. Core has no tiles and lists its exercises.
  /// [all] is them before the filter.
  Widget _groupList(
    BodyGroup group, {
    required List<Exercise> all,
    required List<Exercise> shown,
    required bool Function(Exercise, _Sub) inSub,
    required Widget Function(Exercise) row,
  }) {
    final subs = _Sub.of(group);
    // Core has no tiles, so it lists its exercises; the others open through
    // their tiles.
    final listed = subs.isEmpty ? shown : const <Exercise>[];
    return ListView(
      key: ValueKey(group),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        ..._heading(
          title: group.label,
          count: shown.length,
          art: BodyArt.group(group),
          onBack: () => setState(() => _group = null),
          tooltip: 'Back to body parts',
        ),
        if (subs.isNotEmpty)
          BodyTileGrid([
            for (final s in subs)
              _subTile(s, shown.where((e) => inSub(e, s)).length),
          ]),
        for (final e in listed) row(e),
        if (shown.isEmpty)
          ..._empty(group.label.toLowerCase(), all: all.length),
      ],
    );
  }

  /// Opens [s] (or goes back to the tiles) with its search empty.
  void _openSub(_Sub? s) => setState(() {
    _sub = s;
    _subQuery.clear();
  });

  Widget _subTile(_Sub s, int n) => BodyTile(
    art: s.art,
    name: s.label,
    color: NightColors.card,
    empty: n == 0,
    count: n == 0
        ? 'None'
        : _filter == _Filter.custom
        ? '$n custom'
        : plural(n, 'exercise'),
    onTap: () => _openSub(s),
  );

  /// One muscle's or part's exercises, A to Z, with a search of just these.
  Widget _subList(
    BodyGroup group,
    _Sub sub, {
    required List<Exercise> all,
    required List<Exercise> shown,
    required Widget Function(Exercise) row,
  }) {
    final typed = _subQuery.text.trim();
    final found = typed.isEmpty
        ? shown
        : [
            for (final e in shown)
              if (ExerciseCatalog.matches(typed, e.name)) e,
          ];
    return ListView(
      key: ValueKey(sub.label),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        ..._heading(
          title: sub.label,
          count: shown.length,
          art: sub.art,
          onBack: () => _openSub(null),
          tooltip: 'Back to ${group.label.toLowerCase()}',
          search: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: TextField(
              controller: _subQuery,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search ${sub.label.toLowerCase()}',
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
        ),
        if (typed.isNotEmpty && shown.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              found.isEmpty
                  ? 'No exercise matches. Try another word.'
                  : plural(found.length, 'exercise'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        for (final e in found) row(e),
        if (shown.isEmpty) ..._empty(sub.label.toLowerCase(), all: all.length),
      ],
    );
  }

  Widget _chip() => _FilterControl(
    value: _filter,
    onChanged: (f) => setState(() => _filter = f),
  );
}

/// Which exercises the screen lists.
enum _Filter {
  all('All'),
  library('Library'),
  custom('Custom');

  const _Filter(this.label);

  final String label;

  bool admits(Exercise e) => switch (this) {
    all => true,
    library => e.catalogId != null,
    custom => e.custom,
  };
}

/// The filter as one track with a lifted segment that slides to the pick.
class _FilterControl extends StatelessWidget {
  const _FilterControl({required this.value, required this.onChanged});

  final _Filter value;
  final ValueChanged<_Filter> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = _Filter.values.indexOf(value);
    final n = _Filter.values.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: NightColors.card,
          borderRadius: BorderRadius.circular(14),
        ),
        child: SizedBox(
          height: 48,
          child: Stack(
            children: [
              // The lifted segment sits 4dp in; the taps below fill all 48dp.
              Padding(
                padding: const EdgeInsets.all(4),
                child: AnimatedAlign(
                  duration: Motion.reduced(context)
                      ? Duration.zero
                      : Motion.medium,
                  curve: Motion.easeInOut,
                  alignment: Alignment(-1 + 2 * at / (n - 1), 0),
                  child: FractionallySizedBox(
                    widthFactor: 1 / n,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: NightColors.rule,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final f in _Filter.values)
                    Expanded(
                      child: Semantics(
                        container: true,
                        button: true,
                        selected: f == value,
                        label: f.label,
                        excludeSemantics: true,
                        onTap: () => onChanged(f),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onChanged(f),
                          child: Center(
                            child: Text(
                              f.label,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: f == value
                                    ? AppColors.ink
                                    : AppColors.inkSoft,
                                fontWeight: f == value
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Edit { muscles, match, custom, rename }

/// One exercise: how much it's been done, and the ways to change what the
/// library says about it.
class _ExerciseSheet extends StatelessWidget {
  const _ExerciseSheet({
    required this.log,
    required this.catalog,
    required this.exercise,
    required this.now,
  });

  final FitnessLog log;
  final ExerciseCatalog catalog;
  final Exercise exercise;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = exercise;
    final used = log.usage(e.id);
    final done = log.lastDone(e.id);
    final last = done == null ? null : lastLabel(done, now);
    final linked = e.catalogId == null ? null : catalog.byId(e.catalogId!);
    final muscles = muscleLabels(musclesOf(log, catalog, e));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(e.name, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 2),
        Text(
          used.sets == 0
              ? [
                  'Not done yet',
                  ?linked?.equipmentLabel,
                ].where((s) => s.isNotEmpty).join(' · ')
              : [
                  plural(used.sets, 'set'),
                  if (last != null)
                    last.startsWith('last ')
                        ? 'last done ${last.substring(5)}'
                        : last,
                ].join(' · '),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        _SheetRow(
          label: 'Muscles',
          value: muscles.isEmpty ? 'None' : muscles,
          onTap: () => Navigator.of(context).pop(_Edit.muscles),
        ),
        // A library exercise is the library's: only its muscles change.
        if (e.custom)
          _SheetRow(
            label: 'Name',
            value: e.name,
            onTap: () => Navigator.of(context).pop(_Edit.rename),
          ),
        if (linked == null)
          _SheetRow(
            label: 'Library match',
            value: e.custom ? 'Custom' : 'None',
            onTap: () => Navigator.of(context).pop(_Edit.match),
          ),
        const SizedBox(height: 8),
        if (!e.custom && linked == null)
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => Navigator.of(context).pop(_Edit.custom),
            child: const Text('Make it custom'),
          ),
      ],
    );
  }
}

/// A label on the left, its value and a chevron on the right.
class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label, value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: '$label, $value',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: NightColors.rule)),
          ),
          child: Row(
            children: [
              Text(label, style: theme.textTheme.bodyMedium),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, color: AppColors.inkSoft),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tile inside a group: one muscle, or one part of the chest or shoulders.
class _Sub {
  _Sub.muscle(Muscle this.muscle)
    : label = muscle.label,
      art = BodyArt.muscle(muscle),
      part = null;

  _Sub.part(MusclePart this.part)
    : label = part.label,
      art = BodyArt.part(part),
      muscle = null;

  final String label;
  final BodyArt art;
  final Muscle? muscle;
  final MusclePart? part;

  /// [g]'s tiles, as the exercise picker has them; core has none.
  static List<_Sub> of(BodyGroup g) => switch (g) {
    BodyGroup.chest || BodyGroup.shoulders => [
      for (final p in MusclePart.values)
        if (p.muscle.group == g) _Sub.part(p),
    ],
    BodyGroup.back ||
    BodyGroup.arms ||
    BodyGroup.legs => [for (final m in tileMuscles(g)) _Sub.muscle(m)],
    BodyGroup.core => const [],
  };
}
