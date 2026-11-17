import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/fitness.dart';

/// Picks an exercise, or makes a new one from what was typed. [skip] holds
/// the ids already in the workout.
///
/// Swiping one left deletes it; [usage] says what goes with it. Deletes wait
/// for the sheet to close so they can be undone, then go to [onDelete].
Future<Exercise?> pickExercise(
  BuildContext context, {
  required List<Exercise> known,
  required Set<String> skip,
  String title = 'Add exercise',
  ({int workouts, int sets}) Function(String id)? usage,
  void Function(Exercise)? onDelete,
}) async {
  final deleted = <Exercise>[];
  final picked = await showModalBottomSheet<Exercise>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: NightColors.card,
    showDragHandle: true,
    builder: (context) => _Picker(
      known: known,
      skip: skip,
      title: title,
      usage: usage,
      canDelete: onDelete != null,
      deleted: deleted,
    ),
  );
  for (final e in deleted) {
    onDelete?.call(e);
  }
  return picked;
}

class _Picker extends StatefulWidget {
  const _Picker({
    required this.known,
    required this.skip,
    required this.title,
    required this.deleted,
    this.usage,
    this.canDelete = false,
  });

  final List<Exercise> known;
  final Set<String> skip;
  final String title;
  final ({int workouts, int sets}) Function(String id)? usage;
  final bool canDelete;

  /// Deleted while the sheet is open, newest last; done once it closes.
  final List<Exercise> deleted;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  final _query = TextEditingController();

  List<Exercise> get _deleted => widget.deleted;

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final typed = _query.text.trim();
    final key = typed.toLowerCase();
    final gone = {for (final e in _deleted) e.id};
    final left = [
      for (final e in widget.known)
        if (!gone.contains(e.id)) e,
    ];
    final matches = [
      for (final e in left)
        if (!widget.skip.contains(e.id) &&
            (key.isEmpty || e.name.toLowerCase().contains(key)))
          e,
    ];
    final exact = left.any((e) => e.name.trim().toLowerCase() == key);
    final canMake = typed.isNotEmpty && !exact && typed.length <= 80;
    final canDelete = widget.canDelete;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(widget.title, style: theme.textTheme.headlineSmall),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
              child: TextField(
                controller: _query,
                autofocus: true,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (canMake) {
                    _make(typed);
                  } else if (matches.length == 1) {
                    Navigator.of(context).pop(matches.first);
                  }
                },
                decoration: const InputDecoration(
                  labelText: 'Search, or type a new one',
                  counterText: '',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  if (_deleted.isNotEmpty)
                    _Undo(
                      name: _deleted.last.name,
                      onUndo: () => setState(_deleted.removeLast),
                    ),
                  if (canMake)
                    _Row(
                      leading: const Icon(Icons.add, color: AppColors.ink),
                      label: 'Add “$typed”',
                      onTap: () => _make(typed),
                    ),
                  for (final e in matches)
                    if (canDelete)
                      Dismissible(
                        key: ValueKey(e.id),
                        direction: DismissDirection.endToStart,
                        confirmDismiss: (_) => _confirm(e),
                        onDismissed: (_) => setState(() => _deleted.add(e)),
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 24),
                          color: AppColors.seal,
                          child: const Icon(
                            Icons.delete_outline,
                            color: NightColors.ground,
                          ),
                        ),
                        child: _Row(
                          label: e.name,
                          onTap: () => Navigator.of(context).pop(e),
                        ),
                      )
                    else
                      _Row(
                        label: e.name,
                        onTap: () => Navigator.of(context).pop(e),
                      ),
                  if (matches.isEmpty && !canMake)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                      child: Text(
                        left.isEmpty
                            ? 'Type the name, variation included, like '
                                  '“Cable side delts”.'
                            : 'Nothing else matches.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.inkSoft,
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

  void _make(String name) =>
      Navigator.of(context).pop(Exercise(id: newId(), name: name));
}

/// A row that runs edge to edge, its padding inside.
class _Row extends StatelessWidget {
  const _Row({required this.label, required this.onTap, this.leading});

  final String label;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NightColors.card,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: NightColors.rule)),
          ),
          child: Row(
            children: [
              if (leading case final l?) ...[l, const SizedBox(width: 12)],
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
