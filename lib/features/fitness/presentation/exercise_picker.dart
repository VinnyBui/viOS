import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../data/fitness_providers.dart';
import '../domain/catalog.dart';
import '../domain/fitness.dart';
import 'body_figure.dart';
import 'fitness_widgets.dart';
import 'library_widgets.dart';
import 'tag_sheet.dart';

/// Picks an exercise from the user's own and the library's, or makes a new
/// one from what was typed. [skip] holds the ids already in the workout.
///
/// It opens on six body-group tiles, the ones [workoutName] suggests first. A
/// tile opens a tile per muscle (or part of the chest or shoulders), and one
/// of those its exercises, A to Z; core goes straight to its list. Typing on
/// the first screen searches everything, inside a group only that group. A
/// library exercise comes back as a new one linked to it (or the user's own
/// when they already have it); typed text comes back as a custom exercise,
/// tagged with the open group's muscles or, from the first screen, whatever
/// the tag sheet gives.
///
/// [libraryOnly] is for matching an existing exercise: the user's own custom
/// exercises (except those in [skip]) then library rows, [initialQuery]
/// already typed, no tiles and no add row. A library row comes back with the
/// library's name and id, under the user's id when they already have it; a
/// custom one comes back as it is, with no library id.
///
/// Swiping one of the user's own left deletes it; [usage] says what goes with
/// it. Deletes wait for the sheet to close so they can be undone, then go to
/// [onDelete].
///
/// [catalog] is what's loaded when the sheet opens, null while the library is
/// still loading or failed. The sheet watches [exerciseCatalogProvider], so
/// the library rows and set counts appear the moment it arrives; until then
/// the tiles (without counts) and the user's own exercises work.
Future<Exercise?> pickExercise(
  BuildContext context, {
  required FitnessLog log,
  required ExerciseCatalog? catalog,
  required String workoutName,
  required Set<String> skip,
  String title = 'Add exercise',
  ({int workouts, int sets}) Function(String id)? usage,
  void Function(Exercise)? onDelete,
  bool libraryOnly = false,
  String initialQuery = '',
  DateTime? now,
}) async {
  final deleted = <Exercise>[];
  final picked = await showModalBottomSheet<Exercise>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: NightColors.card,
    showDragHandle: true,
    builder: (context) => _Picker(
      log: log,
      catalog: catalog,
      workoutName: workoutName,
      skip: skip,
      title: title,
      usage: usage,
      canDelete: onDelete != null,
      deleted: deleted,
      libraryOnly: libraryOnly,
      initialQuery: initialQuery,
      now: now ?? DateTime.now(),
    ),
  );
  for (final e in deleted) {
    onDelete?.call(e);
  }
  return picked;
}

/// One row of a list: the user's own exercise or a library one.
class _Item {
  const _Item.own(Exercise this.own) : lib = null;
  const _Item.lib(CatalogExercise this.lib) : own = null;

  final Exercise? own;
  final CatalogExercise? lib;

  String get name => own?.name ?? lib!.name;
}

int _byName(_Item a, _Item b) =>
    a.name.toLowerCase().compareTo(b.name.toLowerCase());

/// A tile inside a group: one muscle, or one part of the chest or shoulders.
/// Core has neither and is its own list.
class _Section {
  _Section.muscle(Muscle m)
    : label = m.label,
      art = BodyArt.muscle(m),
      muscle = m,
      part = null;

  _Section.part(MusclePart p)
    : label = p.label,
      art = BodyArt.part(p),
      muscle = null,
      part = p;

  _Section.group(BodyGroup g)
    : label = g.label,
      art = BodyArt.group(g),
      muscle = null,
      part = null;

  final String label;
  final BodyArt art;
  final Muscle? muscle;
  final MusclePart? part;
}

List<_Section> _sectionsOf(BodyGroup g) => switch (g) {
  BodyGroup.chest || BodyGroup.shoulders => [
    for (final p in MusclePart.values)
      if (p.muscle.group == g) _Section.part(p),
  ],
  BodyGroup.back ||
  BodyGroup.arms ||
  BodyGroup.legs => [for (final m in tileMuscles(g)) _Section.muscle(m)],
  BodyGroup.core => const [],
};

class _Picker extends ConsumerStatefulWidget {
  const _Picker({
    required this.log,
    required this.catalog,
    required this.workoutName,
    required this.skip,
    required this.title,
    required this.deleted,
    required this.libraryOnly,
    required this.initialQuery,
    required this.now,
    this.usage,
    this.canDelete = false,
  });

  final FitnessLog log;
  final ExerciseCatalog? catalog;
  final String workoutName;
  final Set<String> skip;
  final String title;
  final ({int workouts, int sets}) Function(String id)? usage;
  final bool canDelete, libraryOnly;
  final String initialQuery;
  final DateTime now;

  /// Deleted while the sheet is open, newest last; done once it closes.
  final List<Exercise> deleted;

  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

class _PickerState extends ConsumerState<_Picker> {
  late final _query = TextEditingController(text: widget.initialQuery);

  /// The open group and the tile opened inside it; none on the first tiles.
  BodyGroup? _group;
  _Section? _section;

  /// The library as of the last build: the provider's, or what the sheet
  /// opened with.
  ExerciseCatalog? _catalog;
  List<BodyGroup> _suggested = const [];

  List<Exercise> get _deleted => widget.deleted;
  FitnessLog get _log => widget.log;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<bool> _confirm(Exercise e) async {
    final used = widget.usage?.call(e.id);
    if (used == null || used.sets == 0) return true;
    final sure = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      builder: (context) => _ConfirmDelete(exercise: e, usage: used),
    );
    return sure ?? false;
  }

  /// The user's exercises still on offer.
  List<Exercise> get _mine {
    final gone = {for (final e in _deleted) e.id};
    return [
      for (final e in _log.exercises)
        if (!gone.contains(e.id)) e,
    ];
  }

  /// The user's exercise [c] already is, if any: linked to it or named the
  /// same.
  Exercise? _mineFor(CatalogExercise c) {
    final key = nameKey(c.name);
    for (final e in _mine) {
      if (e.catalogId == c.id || nameKey(e.name) == key) return e;
    }
    return null;
  }

  /// [e] as the library knows it: one the user hasn't matched yet, named
  /// like a library exercise, reads as that exercise, so it sits in the same
  /// groups until it's matched for real.
  Exercise _resolve(Exercise e) {
    if (e.catalogId != null || e.custom || e.muscles.isNotEmpty) return e;
    final key = nameKey(e.name);
    for (final c in _catalog?.all ?? const <CatalogExercise>[]) {
      if (nameKey(c.name) == key) return e.copyWith(catalogId: c.id);
    }
    return e;
  }

  Set<BodyGroup> _groupsOfItem(_Item i) {
    if (i.own case final own?) {
      final e = _resolve(own);
      final catalog = _catalog;
      if (catalog != null) return _log.groupsOf(e, catalog);
      return {
        for (final g in BodyGroup.values)
          if (musclesOf(_log, null, e).any(g.muscles.contains)) g,
      };
    }
    final c = i.lib!;
    return {
      for (final g in BodyGroup.values)
        if (c.primary.any(g.muscles.contains)) g,
    };
  }

  /// A group's exercises, A to Z: the user's own and the library's it
  /// doesn't already have.
  List<_Item> _inGroup(BodyGroup g) {
    final out = <_Item>[];
    final covered = <String>{};
    for (final e in _mine) {
      if (e.catalogId case final id?) covered.add(id);
      covered.add(nameKey(e.name));
      if (widget.skip.contains(e.id)) continue;
      if (!_groupsOfItem(_Item.own(e)).contains(g)) continue;
      out.add(_Item.own(e));
    }
    for (final c in _catalog?.inGroup(g) ?? const []) {
      if (covered.contains(c.id) || covered.contains(nameKey(c.name))) {
        continue;
      }
      out.add(_Item.lib(c));
    }
    return out..sort(_byName);
  }

  List<Muscle> _musclesOfItem(_Item i) =>
      i.lib?.primary ?? musclesOf(_log, _catalog, _resolve(i.own!));

  /// The parts of the chest or shoulders [i] is listed under.
  Set<MusclePart> _partsOfItem(_Item i) {
    if (i.own case final own?) {
      return _log.partsOf(_resolve(own), _catalog ?? ExerciseCatalog.empty);
    }
    final part = i.lib!.part;
    return {if (part != null && i.lib!.primary.contains(part.muscle)) part};
  }

  /// [items] that belong on [s]'s list.
  List<_Item> _inSection(List<_Item> items, _Section s) => [
    for (final i in items)
      if (s.part != null
          ? _partsOfItem(i).contains(s.part)
          : s.muscle == null || _musclesOfItem(i).contains(s.muscle))
        i,
  ];

  /// What [typed] finds in the user's exercises and the library, the
  /// suggested groups first, A to Z within each.
  List<_Item> _found(String typed) {
    final catalog = _catalog;
    final out = <_Item>[];
    if (widget.libraryOnly) {
      // The user's own custom exercises come first: a match to one merges.
      for (final e in _mine) {
        if (e.custom &&
            !widget.skip.contains(e.id) &&
            ExerciseCatalog.matches(typed, e.name)) {
          out.add(_Item.own(e));
        }
      }
      out.sort(_byName);
      if (catalog == null) return out;
      final hits = typed.isEmpty ? catalog.all : catalog.search(typed);
      // Nothing matches: fall back to the whole library, A to Z.
      final library = [
        for (final c in hits.isEmpty ? catalog.all : hits) _Item.lib(c),
      ]..sort(_byName);
      return out..addAll(library);
    }
    final covered = <String>{};
    for (final e in _mine) {
      if (e.catalogId case final id?) covered.add(id);
      covered.add(nameKey(e.name));
      if (widget.skip.contains(e.id)) continue;
      if (ExerciseCatalog.matches(typed, e.name)) out.add(_Item.own(e));
    }
    for (final c in catalog?.search(typed) ?? const []) {
      if (covered.contains(c.id) || covered.contains(nameKey(c.name))) {
        continue;
      }
      out.add(_Item.lib(c));
    }
    int rank(_Item i) => _groupsOfItem(i).any(_suggested.contains) ? 0 : 1;

    return out..sort((a, b) {
      final r = rank(a) - rank(b);
      return r != 0 ? r : _byName(a, b);
    });
  }

  Exercise _linked(CatalogExercise c) {
    final mine = _mineFor(c);
    if (widget.libraryOnly) {
      return Exercise(id: mine?.id ?? newId(), name: c.name, catalogId: c.id);
    }
    return mine ?? Exercise(id: newId(), name: c.name, catalogId: c.id);
  }

  void _pick(_Item i) => Navigator.of(context).pop(i.own ?? _linked(i.lib!));

  Future<void> _make(String typed) async {
    final name = capitalizeWords(typed);
    final group = _group;
    final MuscleTags? tags;
    // Chest and shoulders still have a part to ask for.
    final split =
        group != null && MusclePart.values.any((p) => group == p.muscle.group);
    if (group != null && !split) {
      tags = (muscles: [for (final m in group.muscles) m.id], parts: const []);
    } else {
      final picked = await showTagSheet(context, name: name, open: group);
      if (picked == null || !mounted) return;
      // Skipped from inside a group: it still belongs there.
      tags = group != null && picked.muscles.isEmpty
          ? (muscles: [for (final m in group.muscles) m.id], parts: const [])
          : picked;
    }
    Navigator.of(context).pop(
      Exercise(
        id: newId(),
        name: name,
        custom: true,
        muscles: tags.muscles,
        parts: tags.parts,
      ),
    );
  }

  void _open(BodyGroup g) {
    _query.clear();
    setState(() => _group = g);
  }

  void _openSection(_Section s) {
    _query.clear();
    setState(() => _section = s);
  }

  /// One screen up: a list to its group, a group to the first tiles.
  void _back() {
    _query.clear();
    setState(() {
      if (_section != null) {
        _section = null;
      } else {
        _group = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loaded = ref.watch(exerciseCatalogProvider).value ?? widget.catalog;
    if (!identical(loaded, _catalog)) {
      _catalog = loaded;
      _suggested = loaded == null
          ? const []
          : widget.log.suggestedGroups(widget.workoutName, loaded);
    }
    final typed = _query.text.trim();
    final group = _group;
    final sections = group == null ? const <_Section>[] : _sectionsOf(group);
    // Core has nothing to split, so its group is already the list.
    final section =
        _section ??
        (group != null && sections.isEmpty ? _Section.group(group) : null);
    final typing = typed.isNotEmpty || widget.libraryOnly;
    final inGroup = group == null ? const <_Item>[] : _inGroup(group);
    final found = !typing
        ? const <_Item>[]
        : group == null
        ? _found(typed)
        : [
            for (final i in inGroup)
              if (ExerciseCatalog.matches(typed, i.name)) i,
          ];
    final exact =
        typed.isNotEmpty &&
        (_mine.any((e) => nameKey(e.name) == nameKey(typed)) ||
            (_catalog?.all.any((c) => nameKey(c.name) == nameKey(typed)) ??
                false));
    final canMake =
        !widget.libraryOnly && typed.isNotEmpty && !exact && typed.length <= 80;
    final pending = _catalog == null
        ? const CatalogPending(padding: _pendingPad)
        : null;
    final catalog = _catalog;
    final libraryMiss =
        widget.libraryOnly &&
        typed.isNotEmpty &&
        catalog != null &&
        catalog.search(typed).isEmpty;
    final alreadyIn =
        !widget.libraryOnly &&
        typed.isNotEmpty &&
        found.isEmpty &&
        _mine.any(
          (e) =>
              widget.skip.contains(e.id) && nameKey(e.name) == nameKey(typed),
        );
    final list = !widget.libraryOnly && section != null;

    final Widget body;
    if (typing) {
      body = _Results(
        key: const ValueKey('results'),
        items: found,
        typed: typed,
        canMake: canMake,
        notice: libraryMiss
            ? 'No library exercise matches. Try fewer words.'
            : null,
        emptyText: alreadyIn ? 'Already in this workout' : null,
        onMake: () => _make(typed),
        rowFor: _row,
        group: widget.libraryOnly ? null : group,
        pending: pending,
        undo: _undo(),
      );
    } else if (group == null) {
      body = _Tiles(
        key: const ValueKey('tiles'),
        suggested: _suggested,
        count: _catalog == null ? null : (g) => _inGroup(g).length,
        pending: pending,
        onOpen: _open,
        undo: _undo(),
      );
    } else if (section == null) {
      body = _Sections(
        key: ValueKey(group),
        sections: sections,
        count: _catalog == null ? null : (s) => _inSection(inGroup, s).length,
        onOpen: _openSection,
        // The user's own that no part claims, so they stay reachable.
        yours: group == BodyGroup.chest || group == BodyGroup.shoulders
            ? [
                for (final i in inGroup)
                  if (i.own != null &&
                      !_partsOfItem(i).any((p) => p.muscle.group == group))
                    i,
              ]
            : const [],
        rowFor: _row,
        pending: pending,
        undo: _undo(),
      );
    } else {
      body = _SectionList(
        key: ValueKey('${group.name}-${section.label}'),
        items: _inSection(inGroup, section),
        rowFor: (i) => _row(i, muscle: false),
        pending: pending,
        undo: _undo(),
      );
    }

    return PopScope(
      canPop: group == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.85,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (group == null || widget.libraryOnly)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    widget.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall,
                  ),
                )
              else
                Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: IconButton(
                        onPressed: _back,
                        tooltip: _section == null
                            ? 'Back to body parts'
                            : 'Back to ${group.label.toLowerCase()}',
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        icon: const Icon(
                          Icons.chevron_left,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          section?.label ?? group.label,
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                    ),
                    if (section != null && fitsHeadingFigure(context)) ...[
                      const SizedBox(width: 8),
                      BodyFigure(section.art, width: 48, height: 72),
                    ],
                    const SizedBox(width: 24),
                  ],
                ),
              if (list)
                Container(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: NightColors.rule)),
                  ),
                  child: Text(
                    _catalog == null
                        ? ''
                        : plural(
                            _inSection(inGroup, section).length,
                            'exercise',
                          ),
                    style: theme.textTheme.bodySmall,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
                  child: TextField(
                    controller: _query,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      if (found.length == 1 && !canMake) {
                        _pick(found.first);
                      } else if (found.isEmpty && canMake) {
                        _make(typed);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: widget.libraryOnly
                          ? 'Search the library'
                          : group == null
                          ? 'Search'
                          : 'Search ${group.label.toLowerCase()}',
                      counterText: '',
                      prefixIcon: const Icon(Icons.search),
                    ),
                  ),
                ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: Motion.fast,
                  // The old view clears quicker than the new one arrives.
                  reverseDuration: Motion.exit,
                  switchInCurve: Motion.easeOut,
                  // Fades only, so reduced motion has nothing to drop.
                  child: body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _undo() => _deleted.isEmpty
      ? null
      : _Undo(
          name: _deleted.last.name,
          onUndo: () => setState(_deleted.removeLast),
        );

  /// [muscle] false leaves the muscle off the second line, on a list that is
  /// already one muscle's.
  Widget _row(_Item i, {bool muscle = true}) {
    if (i.own case final e?) {
      final row = ExerciseListRow(
        name: e.name,
        own: true,
        detail: exerciseDetail(
          log: _log,
          catalog: _catalog,
          exercise: _resolve(e),
          now: widget.now,
          withMuscles: muscle,
        ),
        onTap: () => _pick(i),
      );
      if (!widget.canDelete) return row;
      return Dismissible(
        key: ValueKey(e.id),
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) => _confirm(e),
        onDismissed: (_) => setState(() => _deleted.add(e)),
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          color: AppColors.seal,
          child: const Icon(Icons.delete_outline, color: NightColors.ground),
        ),
        child: row,
      );
    }
    final c = i.lib!;
    return ExerciseListRow(
      key: ValueKey('lib-${c.id}'),
      name: c.name,
      detail: muscle ? catalogDetail(c) : c.equipmentLabel ?? '',
      onTap: () => _pick(i),
    );
  }
}

/// Where the "library isn't here" note sits inside a list.
const _pendingPad = EdgeInsets.fromLTRB(24, 8, 24, 8);

/// The six groups; the ones the workout's name suggests first, under their
/// own label.
class _Tiles extends StatelessWidget {
  const _Tiles({
    super.key,
    required this.suggested,
    required this.onOpen,
    this.count,
    this.pending,
    this.undo,
  });

  final List<BodyGroup> suggested;

  /// Null until the library is in.
  final int Function(BodyGroup)? count;
  final void Function(BodyGroup) onOpen;
  final Widget? pending, undo;

  @override
  Widget build(BuildContext context) {
    final rest = [
      for (final g in BodyGroup.values)
        if (!suggested.contains(g)) g,
    ];
    Widget grid(List<BodyGroup> groups) => BodyTileGrid([
      for (final g in groups)
        BodyTile(
          art: BodyArt.group(g),
          name: g.label,
          count: count == null ? null : plural(count!(g), 'exercise'),
          onTap: () => onOpen(g),
        ),
    ]);

    Widget label(String text, double top) => Padding(
      padding: EdgeInsets.fromLTRB(24, top, 24, 8),
      child: SectionLabel(text),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        ?undo,
        ?pending,
        if (suggested.isNotEmpty) ...[
          label('Suggested', 12),
          grid(suggested),
          if (rest.isNotEmpty) label('More', 20),
        ] else
          const SizedBox(height: 8),
        if (rest.isNotEmpty) grid(rest),
      ],
    );
  }
}

/// A group's muscles (or parts) as tiles, then the user's own that are in
/// none of them.
class _Sections extends StatelessWidget {
  const _Sections({
    super.key,
    required this.sections,
    required this.onOpen,
    required this.yours,
    required this.rowFor,
    this.count,
    this.pending,
    this.undo,
  });

  final List<_Section> sections;
  final void Function(_Section) onOpen;
  final List<_Item> yours;
  final Widget Function(_Item) rowFor;
  final int Function(_Section)? count;
  final Widget? pending, undo;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.only(top: 8, bottom: 24),
    children: [
      ?undo,
      ?pending,
      BodyTileGrid([
        for (final s in sections)
          BodyTile(
            art: s.art,
            name: s.label,
            count: count == null ? null : plural(count!(s), 'exercise'),
            onTap: () => onOpen(s),
          ),
      ]),
      if (yours.isNotEmpty) ...[
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 20, 24, 8),
          child: SectionLabel('Yours'),
        ),
        for (final i in yours) rowFor(i),
      ],
    ],
  );
}

/// One muscle's exercises.
class _SectionList extends StatelessWidget {
  const _SectionList({
    super.key,
    required this.items,
    required this.rowFor,
    this.pending,
    this.undo,
  });

  final List<_Item> items;
  final Widget Function(_Item) rowFor;
  final Widget? pending, undo;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.only(bottom: 24),
    children: [
      ?undo,
      ?pending,
      for (final i in items) rowFor(i),
      if (items.isEmpty && pending == null)
        const _Empty('Nothing here yet. Go back and search to add your own.'),
    ],
  );
}

/// What typing finds, then the way to add it as the user's own.
class _Results extends StatelessWidget {
  const _Results({
    super.key,
    required this.items,
    required this.typed,
    required this.canMake,
    required this.onMake,
    required this.rowFor,
    this.notice,
    this.emptyText,
    this.group,
    this.pending,
    this.undo,
  });

  final List<_Item> items;
  final String typed;
  final bool canMake;
  final VoidCallback onMake;
  final Widget Function(_Item) rowFor;

  /// Shown above the rows, and what to say instead of the default when empty.
  final String? notice, emptyText;

  /// The group searched; null for everything.
  final BodyGroup? group;
  final Widget? pending, undo;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        ?undo,
        ?pending,
        if (notice case final n?)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: _Empty(n)),
        if (group != null && items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
            child: Text(
              '${items.length} in ${group!.label}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        for (final i in items) rowFor(i),
        if (canMake)
          Material(
            color: NightColors.card,
            child: InkWell(
              onTap: onMake,
              child: Container(
                constraints: const BoxConstraints(minHeight: 64),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 10,
                ),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: NightColors.rule)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.add, color: AppColors.ink),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Add “$typed” as your own',
                        style: Theme.of(context).textTheme.bodyLarge
                            ?.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (items.isEmpty && !canMake && pending == null)
          _Empty(
            emptyText ??
                (group == null
                    ? 'Nothing here yet. Search, or add your own.'
                    : 'No matches in ${group!.label}. Go back to search '
                          'everything.'),
          ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: AppColors.inkSoft),
    ),
  );
}

class _Undo extends StatelessWidget {
  const _Undo({required this.name, required this.onUndo});

  final String name;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.only(left: 24, right: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Deleted $name',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.inkSoft,
              ),
            ),
          ),
          TextButton(onPressed: onUndo, child: const Text('Undo')),
        ],
      ),
    );
  }
}

class _ConfirmDelete extends StatelessWidget {
  const _ConfirmDelete({required this.exercise, required this.usage});

  final Exercise exercise;
  final ({int workouts, int sets}) usage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = usage.workouts;
    final s = usage.sets;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Delete ${exercise.name}?',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'It’s in $w past ${w == 1 ? 'workout' : 'workouts'}. '
              'Its $s ${s == 1 ? 'set' : 'sets'} there go too.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.inkSoft,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.seal,
                foregroundColor: NightColors.ground,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete exercise'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
