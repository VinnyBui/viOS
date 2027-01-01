import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../fitness/domain/fitness.dart' show newId;
import '../data/split_group_providers.dart';
import '../domain/split_draft.dart';
import '../domain/split_group.dart';
import '../domain/split_group_repository.dart';
import '../domain/split_math.dart';
import 'group_bill.dart';
import 'split_widgets.dart';

class GroupNewScreen extends StatelessWidget {
  const GroupNewScreen({super.key});

  @override
  Widget build(BuildContext context) => const _GroupForm();
}

class GroupEditScreen extends StatelessWidget {
  const GroupEditScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context) => GroupLoader(
    groupId: groupId,
    builder: (group) => _GroupForm(group: group),
  );
}

class _GroupForm extends ConsumerStatefulWidget {
  const _GroupForm({this.group});

  /// The group being edited; a new one when null.
  final SplitGroup? group;

  @override
  ConsumerState<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends ConsumerState<_GroupForm> {
  late final _name = TextEditingController(text: widget.group?.name);
  final _people = <TextEditingController>[];

  /// The saved person behind a field. New fields aren't in here.
  final _ids = <TextEditingController, String>{};

  /// Ids are made here and kept for every try, since a save that failed may
  /// still have reached the server.
  late final _groupId = newId();
  late final _meId = newId();
  final _newIds = <TextEditingController, String>{};

  /// New people an edit has tried to add, including any taken out since.
  final _sent = <String>{};
  var _tried = false;

  /// Taken out, and fading away. Gone from what gets saved already.
  final _leaving = <TextEditingController>{};
  var _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final p in widget.group?.people ?? const <GroupPerson>[]) {
      if (p.isMe) continue;
      final c = TextEditingController(text: p.name);
      _people.add(c);
      _ids[c] = p.id;
    }
    if (_people.isEmpty) _people.add(TextEditingController());
  }

  @override
  void dispose() {
    _name.dispose();
    for (final c in _people) {
      c.dispose();
    }
    super.dispose();
  }

  Iterable<TextEditingController> get _staying =>
      _people.where((c) => !_leaving.contains(c));

  List<String> get _names => [
    for (final c in _staying)
      if (c.text.trim().isNotEmpty) c.text.trim(),
  ];

  /// A blank new field is skipped, but a saved person needs a name.
  bool get _ready =>
      _name.text.trim().isNotEmpty &&
      _names.isNotEmpty &&
      _ids.keys.every((c) => c.text.trim().isNotEmpty);

  List<GroupPerson> get _newPeople => [
    for (final c in _staying)
      if (!_ids.containsKey(c) && c.text.trim().isNotEmpty)
        GroupPerson(id: _newIds.putIfAbsent(c, newId), name: c.text.trim()),
  ];

  /// Whether there's anything to save. A new group always has.
  bool get _changed {
    final group = widget.group;
    // After a failed edit the server may differ from [group], even if the
    // fields are back to matching it.
    if (group == null || _tried) return true;
    return _name.text.trim() != group.name ||
        _ids.length != group.people.length - 1 ||
        _names.length != _ids.length ||
        _ids.entries.any(
          (e) => e.key.text.trim() != group.person(e.value).name,
        );
  }

  void _drop(TextEditingController person) {
    setState(() {
      _people.remove(person);
      _leaving.remove(person);
    });
    person.dispose();
  }

  void _remove(TextEditingController person) {
    final group = widget.group;
    final id = _ids[person];
    if (group != null &&
        id != null &&
        group.bills.any((b) => b.paidBy == id || b.shares.containsKey(id))) {
      // Inline, since a snackbar would sit over Save changes.
      setState(() {
        _error =
            '${group.person(id).name} is on a bill. '
            'Take them off it first.';
      });
      return;
    }
    setState(() {
      _ids.remove(person);
      _error = null;
      _leaving.add(person);
    });
    if (Motion.reduced(context)) _drop(person);
  }

  Future<void> _run(Future<void> Function() call) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await call();
    } on SplitGroupFailure catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  Future<void> _start() => _run(() async {
    await ref
        .read(splitGroupRepositoryProvider)
        .createGroup(
          _groupId,
          name: _name.text,
          people: [
            GroupPerson(id: _meId, name: '', isMe: true),
            ..._newPeople,
          ],
        );
    if (!mounted) return;
    ref.invalidate(splitGroupsProvider);
    context.pushReplacement(Routes.splitGroup(_groupId));
  });

  Future<void> _save(SplitGroup group) => _run(() async {
    final others = group.people.where((p) => !p.isMe);
    final added = _newPeople;
    final addedIds = {for (final p in added) p.id};
    final renamed = {
      for (final MapEntry(key: c, value: id) in _ids.entries)
        if (_tried || c.text.trim() != group.person(id).name) id: c.text,
    };
    final removed = {
      for (final p in others)
        if (!_ids.containsValue(p.id)) p.id,
      ..._sent,
    }.difference(addedIds);
    _sent.addAll(addedIds);
    _tried = true;
    await ref
        .read(splitGroupRepositoryProvider)
        .updateGroup(
          group.id,
          name: _name.text,
          renamed: renamed,
          added: added,
          addAt: group.people.length,
          removed: [...removed],
        );
    if (!mounted) return;
    ref.invalidate(splitGroupsProvider);
    context.pop();
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final group = widget.group;
    final initials = uniqueInitials([
      '',
      for (final c in _people) c.text.trim(),
    ]);
    return SplitPage(
      title: group == null ? 'New group' : 'Edit group',
      subtitle: group == null ? "You're already in it." : null,
      content: [
        const SizedBox(height: 24),
        TextField(
          controller: _name,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Group name',
            counterText: '',
          ),
        ),
        const SizedBox(height: 24),
        NameRow(
          editable: false,
          face: Face(person: 0, initials: initials[0], size: 28),
          child: Text('Me', style: theme.textTheme.bodyLarge),
        ),
        for (final (i, c) in _people.indexed)
          AnimatedOpacity(
            key: ObjectKey(c),
            duration: Motion.fast,
            opacity: _leaving.contains(c) ? 0 : 1,
            onEnd: _leaving.contains(c) ? () => _drop(c) : null,
            child: AnimatedSize(
              duration: Motion.fast,
              curve: Motion.easeInOut,
              alignment: Alignment.topCenter,
              child: _leaving.contains(c)
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: NameRow(
                        face: Face(
                          person: i + 1,
                          initials: initials[i + 1],
                          size: 28,
                        ),
                        trailing: _staying.length > 1
                            ? IconButton(
                                tooltip: c.text.trim().isEmpty
                                    ? 'Remove person ${i + 2}'
                                    : 'Remove ${c.text.trim()}',
                                onPressed: () => _remove(c),
                                icon: const Icon(Icons.close, size: 20),
                              )
                            : null,
                        child: TextField(
                          controller: c,
                          maxLength: 60,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Person ${i + 2}',
                            counterText: '',
                            filled: false,
                            isDense: true,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        const SizedBox(height: 8),
        if (_staying.length < SplitDraft.maxPeople - 1)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  setState(() => _people.add(TextEditingController())),
              icon: const Icon(Icons.add),
              label: const Text('Add someone'),
            ),
          ),
        if (_error case final error?) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline, size: 20, color: AppColors.seal),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  error,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.seal,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
      footer: SplitFooter(
        ruled: false,
        children: [
          FilledButton(
            onPressed: _ready && _changed && !_saving
                ? (group == null ? _start : () => _save(group))
                : null,
            child: Text(group == null ? 'Start group' : 'Save changes'),
          ),
        ],
      ),
    );
  }
}
