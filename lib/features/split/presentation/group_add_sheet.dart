import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/split_draft.dart';
import '../domain/split_draft_json.dart';
import '../domain/split_group.dart';
import 'group_bill.dart';
import 'split_controller.dart';
import 'split_tab_screen.dart';
import 'split_widgets.dart';

enum _Source { camera, gallery, typed }

typedef _Choice = ({List<String> ids, String paidBy, _Source source});

/// The owner first, then whoever else is on the bill, as the draft wants.
List<String> _namesOf(SplitGroup group, List<String> ids) => [
  for (final id in ids) group.person(id).isMe ? '' : group.person(id).name,
];

/// Asks who's on a new bill and who paid, then starts the usual steps. The
/// group already knows its people, so Who's splitting? is skipped.
Future<void> addBill(
  BuildContext context,
  WidgetRef ref,
  SplitGroup group,
) async {
  final choice = await showModalBottomSheet<_Choice>(
    context: context,
    backgroundColor: NightColors.card,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _BillSheet(group: group),
  );
  if (choice == null || !context.mounted) return;

  Uint8List? photo;
  if (choice.source != _Source.typed) {
    photo = await pickReceipt(
      context,
      ref,
      camera: choice.source == _Source.camera,
    );
    if (photo == null || !context.mounted) return;
  }

  ref
      .read(billTargetProvider.notifier)
      .choose(
        BillTarget(
          groupId: group.id,
          groupName: group.name,
          personIds: choice.ids,
          paidBy: choice.paidBy,
        ),
      );
  final split = ref.read(splitProvider.notifier);
  final people = _namesOf(group, choice.ids);
  if (photo == null) {
    split.start(SplitMode.byItem, people: people);
  } else {
    // Not awaited: the receipt is read while the next screen is filled in.
    split.startScan(SplitMode.byItem, photo, people: people);
  }
  context.push(Routes.splitItems);
}

/// Reopens a saved bill's steps with everything filled in.
Future<void> editBill(
  BuildContext context,
  WidgetRef ref,
  SplitGroup group,
  GroupBill bill,
) async {
  final saved = splitDraftFromJson(bill.draft);
  final choice = await showModalBottomSheet<_Choice>(
    context: context,
    backgroundColor: NightColors.card,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _BillSheet(group: group, bill: bill),
  );
  if (choice == null || !context.mounted) return;

  ref
      .read(billTargetProvider.notifier)
      .choose(
        BillTarget(
          groupId: group.id,
          groupName: group.name,
          personIds: choice.ids,
          paidBy: choice.paidBy,
          billId: bill.id,
          date: bill.date,
        ),
      );
  ref
      .read(splitProvider.notifier)
      .load(
        withPeople(
          saved,
          oldIds: bill.personIds,
          ids: choice.ids,
          names: _namesOf(group, choice.ids),
        ),
      );
  context.push(
    saved.mode == SplitMode.even ? Routes.splitEven : Routes.splitItems,
  );
}

/// Who's on the bill and who paid. For a new bill it ends in the ways to
/// get the bill in; for a saved [bill], in Next.
class _BillSheet extends StatefulWidget {
  const _BillSheet({required this.group, this.bill});

  final SplitGroup group;
  final GroupBill? bill;

  @override
  State<_BillSheet> createState() => _BillSheetState();
}

class _BillSheetState extends State<_BillSheet> {
  late final _on = <String>{
    ...?widget.bill?.personIds,
    if (widget.bill == null) ...[for (final p in widget.group.people) p.id],
  };
  late var _paidBy = widget.bill?.paidBy ?? widget.group.me.id;

  SplitGroup get group => widget.group;

  /// The group's order, so the owner stays first.
  List<String> get _ids => [
    for (final p in group.people)
      if (_on.contains(p.id)) p.id,
  ];

  void _toggle(String id) {
    final person = group.person(id);
    // The owner is on every bill, and a bill needs someone to split with.
    if (person.isMe || (_on.contains(id) && _on.length <= 2)) return;
    HapticFeedback.selectionClick();
    setState(() {
      _on.contains(id) ? _on.remove(id) : _on.add(id);
      if (!_on.contains(_paidBy)) _paidBy = group.me.id;
    });
  }

  void _done(_Source source) => Navigator.pop<_Choice>(context, (
    ids: _ids,
    paidBy: _paidBy,
    source: source,
  ));

  Widget _faces({
    required String label,
    required Iterable<GroupPerson> people,
    required bool Function(String id) on,
    required ValueChanged<String> onTap,
    required List<String> initials,
  }) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: text.bodyMedium?.copyWith(color: AppColors.inkSoft)),
        const SizedBox(height: 4),
        Wrap(
          children: [
            for (final p in people)
              Semantics(
                button: true,
                selected: on(p.id),
                label: p.isMe ? 'You' : p.name,
                excludeSemantics: true,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => onTap(p.id),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Face(
                      person: group.people.indexOf(p),
                      initials: initials[group.people.indexOf(p)],
                      on: on(p.id),
                      offFill: NightColors.rule,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final initials = groupInitials(group);
    final bill = widget.bill;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              bill == null
                  ? 'Add to ${group.name}'
                  : 'Edit ${bill.place.isEmpty ? 'bill' : bill.place}',
              style: text.headlineSmall,
            ),
            const SizedBox(height: 16),
            _faces(
              label: "Who's on it",
              people: group.people,
              on: _on.contains,
              onTap: _toggle,
              initials: initials,
            ),
            const SizedBox(height: 12),
            _faces(
              label: 'Paid by',
              people: group.people.where((p) => _on.contains(p.id)),
              on: (id) => id == _paidBy,
              onTap: (id) {
                HapticFeedback.selectionClick();
                setState(() => _paidBy = id);
              },
              initials: initials,
            ),
            const SizedBox(height: 16),
            if (bill == null) ...[
              FilledButton.icon(
                onPressed: () => _done(_Source.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Scan receipt'),
              ),
              const SizedBox(height: 4),
              Wrap(
                alignment: WrapAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: () => _done(_Source.gallery),
                    child: const Text('Choose a photo'),
                  ),
                  TextButton(
                    onPressed: () => _done(_Source.typed),
                    child: const Text('Type it in'),
                  ),
                ],
              ),
            ] else
              FilledButton(
                onPressed: () => _done(_Source.typed),
                child: const Text('Next'),
              ),
          ],
        ),
      ),
    );
  }
}
