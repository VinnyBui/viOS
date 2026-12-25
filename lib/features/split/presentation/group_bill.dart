import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/skeleton.dart';
import '../../finance/data/finance_providers.dart';
import '../../finance/domain/money.dart';
import '../../finance/presentation/add_transaction_screen.dart';
import '../data/split_group_providers.dart';
import '../domain/split_draft.dart';
import '../domain/split_draft_json.dart';
import '../domain/split_group.dart';
import '../domain/split_group_repository.dart';
import '../domain/split_math.dart';
import 'split_controller.dart';
import 'split_share.dart';
import 'split_widgets.dart';

/// Everyone's initials, in [SplitGroup.people] order.
List<String> groupInitials(SplitGroup group) =>
    uniqueInitials([for (final p in group.people) p.name]);

String personLabel(SplitGroup group, String id) {
  final person = group.person(id);
  return person.isMe ? 'You' : person.name;
}

String dayLabel(DateTime day, DateTime today) =>
    day.year == today.year && day.month == today.month && day.day == today.day
    ? 'Today'
    : shareDate(day);

/// Asks before deleting [group], since a deleted group has no Undo.
Future<bool> confirmDeleteGroup(BuildContext context, SplitGroup group) async {
  final n = group.bills.length;
  final sure = await showModalBottomSheet<bool>(
    context: context,
    // Over the tab bar, which would otherwise stay tappable under it.
    useRootNavigator: true,
    backgroundColor: NightColors.card,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Delete ${group.name}?', style: text.headlineSmall),
              const SizedBox(height: 8),
              Text(switch (n) {
                0 => "This can't be undone.",
                1 => "Its bill goes with it. This can't be undone.",
                _ => "Its $n bills go with it. This can't be undone.",
              }, style: text.bodyLarge?.copyWith(color: NightColors.note)),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.seal,
                  foregroundColor: NightColors.ground,
                ),
                child: const Text('Delete group'),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.inkSoft,
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      );
    },
  );
  return sure ?? false;
}

class GroupLoader extends ConsumerWidget {
  const GroupLoader({super.key, required this.groupId, required this.builder});

  final String groupId;
  final Widget Function(SplitGroup group) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(splitGroupsProvider);
    void retry() => ref.invalidate(splitGroupsProvider);
    if (groups.value case final list?) {
      for (final group in list) {
        if (group.id == groupId) return builder(group);
      }
      return SplitPage(
        title: 'This group is gone',
        subtitle: 'Go back and pick another.',
        content: const [],
      );
    }
    if (groups.hasError) {
      final error = groups.error;
      return SplitPage(
        title: 'Your group',
        subtitle: error is SplitGroupFailure
            ? error.message
            : "Couldn't load your groups. Try again.",
        content: [
          const SizedBox(height: 16),
          OutlinedButton(onPressed: retry, child: const Text('Try again')),
        ],
      );
    }
    final text = Theme.of(context).textTheme;
    return SplitPage(
      content: [
        Skeleton(
          label: 'Loading your group',
          onRetry: retry,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              SkeletonText(style: text.headlineMedium, width: 140),
              const SizedBox(height: 4),
              SkeletonText(style: text.displayLarge, width: 176),
              const SizedBox(height: 8),
              SkeletonText(style: text.bodyLarge, width: 216),
              const SizedBox(height: 24),
              Container(
                decoration: BoxDecoration(
                  color: NightColors.card,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    for (final (name, amount) in const [
                      (112.0, 64.0),
                      (96.0, 56.0),
                    ])
                      Container(
                        constraints: const BoxConstraints(minHeight: 72),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: NightColors.rule),
                          ),
                        ),
                        child: Row(
                          children: [
                            const SkeletonBox(
                              width: 40,
                              height: 40,
                              radius: 20,
                              color: NightColors.rule,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: SkeletonText(
                                style: text.bodyLarge,
                                width: name,
                                color: NightColors.rule,
                              ),
                            ),
                            const SizedBox(width: 12),
                            SkeletonText(
                              style: text.titleMedium,
                              width: amount,
                              color: NightColors.rule,
                            ),
                          ],
                        ),
                      ),
                    Container(
                      constraints: const BoxConstraints(minHeight: 56),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      alignment: AlignmentDirectional.centerStart,
                      child: SkeletonText(
                        style: text.bodyLarge,
                        width: 80,
                        color: NightColors.rule,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Each person's part of [draft], by the group person behind each index.
Map<String, int> billShares(SplitDraft draft, List<String> personIds) {
  final cents = draft.mode == SplitMode.even
      ? draft.evenShares
      : [for (final s in draft.shares) s.totalCents];
  return {for (final (i, id) in personIds.indexed) id: cents[i]};
}

/// Who fronted the bill, when it wasn't the owner.
String? payerName(SplitDraft draft, BillTarget target) {
  final at = target.personIds.indexOf(target.paidBy);
  return at <= 0 ? null : draft.names[at];
}

/// [draft] with the people changed to [ids] and [names]: anyone taken off
/// comes off their items, and everyone's items follow them to their new
/// place in the list.
SplitDraft withPeople(
  SplitDraft draft, {
  required List<String> oldIds,
  required List<String> ids,
  required List<String> names,
}) {
  final moved = {
    for (final (i, id) in oldIds.indexed)
      if (ids.contains(id)) i: ids.indexOf(id),
  };
  return draft.copyWith(
    people: names,
    items: [
      for (final item in draft.items)
        item.copyWith(owners: {for (final o in item.owners) ?moved[o]}),
    ],
  );
}

/// The foot of who owes what for a group's bill: saving it is the one
/// action; sharing and logging the owner's part stay on hand.
class GroupBillFooter extends ConsumerStatefulWidget {
  const GroupBillFooter({
    super.key,
    required this.target,
    required this.draft,
    required this.onShare,
  });

  final BillTarget target;
  final SplitDraft draft;
  final VoidCallback? onShare;

  @override
  ConsumerState<GroupBillFooter> createState() => _GroupBillFooterState();
}

class _GroupBillFooterState extends ConsumerState<GroupBillFooter> {
  var _saving = false;

  /// The owner's part is in Finance, so it isn't offered again.
  var _logged = false;
  var _adding = false;

  Future<void> _addMine(int mine) async {
    final draft = widget.draft;
    _adding = true;
    await context.push(
      Routes.addTransaction,
      extra: EntryPrefill(
        amountCents: mine,
        location: draft.place.trim(),
        items: draft.receiptLines,
        splitBillId: widget.target.billId,
        note:
            'My share of ${formatMoney(draft.totalCents)}, '
            'split ${draft.people.length} ways',
        onSaved: () {
          if (!mounted) return;
          setState(() => _logged = true);
          // Closed before the save finished.
          if (!_adding) _sayAdded();
        },
      ),
    );
    _adding = false;
    if (mounted && _logged) _sayAdded();
  }

  void _sayAdded() => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Added to Finance')));

  Future<void> _save() async {
    final target = widget.target, draft = widget.draft;
    setState(() => _saving = true);
    try {
      await ref
          .read(splitGroupRepositoryProvider)
          .saveBill(
            id: target.billId,
            groupId: target.groupId,
            paidBy: target.paidBy,
            place: draft.place,
            date: target.date ?? ref.read(todayProvider),
            shares: billShares(draft, target.personIds),
            draft: {...draft.toJson(), 'personIds': target.personIds},
          );
    } on SplitGroupFailure catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    ref.invalidate(splitGroupsProvider);
    ref.read(billTargetProvider.notifier).choose(null);
    context.go(Routes.splitGroup(target.groupId));
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target, draft = widget.draft;
    final mine = billShares(draft, target.personIds)[target.personIds.first]!;
    return SplitFooter(
      ruled: false,
      children: [
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(
            target.billId == null
                ? 'Add to ${target.groupName}'
                : 'Save changes',
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.spaceEvenly,
          children: [
            TextButton(
              onPressed: widget.onShare,
              child: const Text('Share totals'),
            ),
            if (mine > 0 && !_logged)
              TextButton(
                onPressed: () => _addMine(mine),
                child: Text('Add my ${formatMoney(mine)}'),
              ),
          ],
        ),
      ],
    );
  }
}
