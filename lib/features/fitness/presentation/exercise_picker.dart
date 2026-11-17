import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/fitness.dart';

/// Picks an exercise, or makes a new one from what was typed. [skip] holds
/// the ids already in the workout.
Future<Exercise?> pickExercise(
  BuildContext context, {
  required List<Exercise> known,
  required Set<String> skip,
  String title = 'Add exercise',
}) {
  return showModalBottomSheet<Exercise>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: NightColors.card,
    showDragHandle: true,
    builder: (context) => _Picker(known: known, skip: skip, title: title),
  );
}

class _Picker extends StatefulWidget {
  const _Picker({required this.known, required this.skip, required this.title});

  final List<Exercise> known;
  final Set<String> skip;
  final String title;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  final _query = TextEditingController();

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final typed = _query.text.trim();
    final key = typed.toLowerCase();
    final matches = [
      for (final e in widget.known)
        if (!widget.skip.contains(e.id) &&
            (key.isEmpty || e.name.toLowerCase().contains(key)))
          e,
    ];
    final exact = widget.known.any((e) => e.name.trim().toLowerCase() == key);
    final canMake = typed.isNotEmpty && !exact && typed.length <= 80;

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
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                children: [
                  if (canMake)
                    _Row(
                      leading: const Icon(Icons.add, color: AppColors.ink),
                      label: 'Add “$typed”',
                      onTap: () => _make(typed),
                    ),
                  for (final e in matches)
                    _Row(
                      label: e.name,
                      onTap: () => Navigator.of(context).pop(e),
                    ),
                  if (matches.isEmpty && !canMake)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        widget.known.isEmpty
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

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.onTap, this.leading});

  final String label;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: 10),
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
    );
  }
}
