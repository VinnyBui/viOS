import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../domain/catalog.dart';
import 'body_figure.dart';
import 'fitness_widgets.dart';
import 'library_widgets.dart';

/// What the muscle screen gives back: library muscle ids and [MusclePart] ids.
typedef MuscleTags = ({List<String> muscles, List<String> parts});

const MuscleTags noTags = (muscles: <String>[], parts: <String>[]);

/// Asks which muscles an exercise trains, on a screen of its own: a tile per
/// body group, each opening its muscles (or the parts of the chest or
/// shoulders). Returns [noTags] for none (Skip, or "Use the library’s muscles"
/// when [fix] is set) and null when it's left with Back. [open] starts inside
/// that group.
Future<MuscleTags?> showTagSheet(
  BuildContext context, {
  required String name,
  List<String> initial = const [],
  Set<MusclePart> parts = const {},
  bool fix = false,
  String? note,
  BodyGroup? open,
  bool cancel = false,
  TextEditingController? nameField,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  // The fitness theme is applied per route, so it has to come along.
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  return navigator.push<MuscleTags>(
    PageRouteBuilder(
      transitionDuration: Motion.enter,
      reverseTransitionDuration: Motion.fast,
      pageBuilder: (context, _, _) => themes.wrap(
        _TagScreen(
          name: name,
          initial: initial,
          parts: parts,
          fix: fix,
          note: note,
          open: open,
          cancel: cancel,
          nameField: nameField,
        ),
      ),
      // Rises like the other full-screen sheets; reduced motion only fades.
      transitionsBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Motion.easeOut,
          reverseCurve: Motion.easeInOut,
        );
        return FadeTransition(
          opacity: curved,
          child: Motion.reduced(context)
              ? child
              : SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.08),
                    end: Offset.zero,
                  ).animate(curved),
                  child: child,
                ),
        );
      },
    ),
  );
}

/// The muscles that are only saved with one of their parts.
final _split = {for (final p in MusclePart.values) p.muscle};

class _TagScreen extends StatefulWidget {
  const _TagScreen({
    required this.name,
    required this.initial,
    required this.parts,
    required this.fix,
    required this.note,
    required this.open,
    required this.cancel,
    required this.nameField,
  });

  /// When set, the name is an editable field on the first screen; the caller
  /// reads it after Save.
  final TextEditingController? nameField;

  final String name;
  final List<String> initial;
  final Set<MusclePart> parts;
  final bool fix;

  /// Editing an exercise that already has muscles: the quiet button leaves
  /// them as they are instead of clearing them.
  final bool cancel;
  final String? note;
  final BodyGroup? open;

  @override
  State<_TagScreen> createState() => _TagScreenState();
}

class _TagScreenState extends State<_TagScreen> {
  /// One part a muscle: were there two, the first in the list wins.
  late final Map<Muscle, MusclePart> _parts = {
    for (final p in MusclePart.values.reversed)
      if (widget.parts.contains(p)) p.muscle: p,
  };

  late final Set<Muscle> _muscles = {
    for (final id in widget.initial) ?Muscle.byId(id),
    ..._parts.keys,
  };

  @override
  void initState() {
    super.initState();
    widget.nameField?.addListener(_nameChanged);
  }

  @override
  void dispose() {
    widget.nameField?.removeListener(_nameChanged);
    super.dispose();
  }

  void _nameChanged() => setState(() {});

  bool get _nameOk => widget.nameField?.text.trim().isNotEmpty ?? true;

  /// The open group; none on the group tiles.
  late BodyGroup? _group = widget.open;

  /// Chest or shoulders picked (on an older exercise) without saying where.
  bool _needsPart(Muscle m) =>
      _split.contains(m) && _muscles.contains(m) && !_parts.containsKey(m);

  void _toggle(Muscle m) => setState(() {
    if (!_muscles.remove(m)) _muscles.add(m);
  });

  void _togglePart(MusclePart p) => setState(() {
    if (_parts[p.muscle] == p) {
      _parts.remove(p.muscle);
      _muscles.remove(p.muscle);
    } else {
      _parts[p.muscle] = p;
      _muscles.add(p.muscle);
    }
  });

  /// In the order of the lists, so the saved order doesn't depend on taps.
  MuscleTags get _chosen => (
    muscles: [
      for (final m in Muscle.values)
        if (_muscles.contains(m)) m.id,
    ],
    parts: [
      for (final p in MusclePart.values)
        if (_parts[p.muscle] == p) p.id,
    ],
  );

  BodyTile _groupTile(BodyGroup g) {
    final only = g.muscles.length == 1 ? g.muscles.single : null;
    // Core has nothing to open: its tile is the muscle.
    final toggles = only != null && !_split.contains(only);
    final needsPart = g.muscles.any(_needsPart);
    final picked = g.muscles.any(_muscles.contains);
    final labels = [
      for (final m in tileMuscles(g))
        if (_muscles.contains(m)) _parts[m]?.label ?? m.label,
    ].join(', ');
    final String detail;
    if (needsPart) {
      detail = 'Pick a part';
    } else if (toggles) {
      detail = only.label;
    } else if (picked) {
      detail = labels;
    } else if (only != null) {
      detail = plural(
        MusclePart.values.where((p) => p.muscle == only).length,
        'part',
      );
    } else {
      detail = plural(g.muscles.length, 'muscle');
    }
    return _tile(
      art: BodyArt.group(g),
      name: g.label,
      detail: detail,
      selected: picked,
      error: needsPart,
      onTap: toggles ? () => _toggle(only) : () => setState(() => _group = g),
    );
  }

  List<BodyTile> _insideTiles(BodyGroup g) => [
    for (final m in tileMuscles(g))
      if (_split.contains(m))
        for (final p in MusclePart.values.where((p) => p.muscle == m))
          _tile(
            art: BodyArt.part(p),
            name: p.label,
            selected: _parts[m] == p,
            onTap: () => _togglePart(p),
          )
      else
        _tile(
          art: BodyArt.muscle(m),
          name: m.label,
          selected: _muscles.contains(m),
          onTap: () => _toggle(m),
        ),
  ];

  BodyTile _tile({
    required BodyArt art,
    required String name,
    required bool selected,
    required VoidCallback onTap,
    String? detail,
    bool error = false,
  }) => BodyTile(
    art: art,
    name: name,
    count: detail,
    countColor: error
        ? AppColors.seal
        : selected
        ? AppColors.inkSoft
        : AppColors.inkMuted,
    selected: selected,
    error: error,
    onTap: onTap,
    color: NightColors.card,
    figure: const Size(80, 120),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final group = _group;
    return PopScope(
      canPop: group == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _group = null);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: AnimatedSwitcher(
                  duration: Motion.fast,
                  reverseDuration: Motion.exit,
                  switchInCurve: Motion.easeOut,
                  // Fades only, so reduced motion has nothing to drop.
                  child: ListView(
                    // Keeps the place on the group tiles while a group is open.
                    key: PageStorageKey(group?.name ?? 'groups'),
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      BackBar(
                        tooltip: group == null ? 'Back' : 'Back to body parts',
                        onBack: group == null
                            ? () => Navigator.of(context).pop()
                            : () => setState(() => _group = null),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                        child: group == null && widget.nameField != null
                            ? TextField(
                                controller: widget.nameField,
                                maxLength: 80,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.done,
                                decoration: const InputDecoration(
                                  labelText: 'Name',
                                  counterText: '',
                                ),
                              )
                            : Semantics(
                                header: true,
                                child: Text(
                                  group?.label ?? widget.name,
                                  style: theme.textTheme.headlineMedium,
                                ),
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 2, 24, 16),
                        child: Text(
                          group == null
                              ? widget.note ?? 'Which muscles does it train?'
                              : widget.name,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      BodyTileGrid(
                        group == null
                            ? [for (final g in BodyGroup.values) _groupTile(g)]
                            : _insideTiles(group),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: NightColors.rule)),
                ),
                child: group == null
                    ? _saveBar(context)
                    : FilledButton(
                        onPressed: () => setState(() => _group = null),
                        child: const Text('Done'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _saveBar(BuildContext context) {
    final missing = [
      for (final m in Muscle.values)
        if (_needsPart(m)) m.label,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (missing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                'Pick a part for ${missing.join(' and ')} to save.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: AppColors.seal),
              ),
            ),
          ),
        FilledButton(
          onPressed: _muscles.isEmpty || missing.isNotEmpty || !_nameOk
              ? null
              : () => Navigator.of(context).pop(_chosen),
          child: const Text('Save'),
        ),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () =>
              Navigator.of(context).pop(widget.cancel ? null : noTags),
          child: Text(
            widget.fix
                ? 'Use the library’s muscles'
                : widget.cancel
                ? 'Cancel'
                : 'Skip',
          ),
        ),
      ],
    );
  }
}

/// Asks for a new name for [name], in a sheet. Null when it's dismissed.
Future<String?> askExerciseName(BuildContext context, String name) =>
    showNightSheet<String>(context, (context) => _NameForm(name: name));

class _NameForm extends StatefulWidget {
  const _NameForm({required this.name});

  final String name;

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> {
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
        Text('Rename exercise', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 16),
        TextField(
          controller: _field,
          autofocus: true,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
          decoration: const InputDecoration(
            labelText: 'Exercise name',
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
