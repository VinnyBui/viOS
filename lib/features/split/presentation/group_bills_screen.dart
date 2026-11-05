import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../finance/data/finance_providers.dart';
import '../../finance/domain/money.dart';
import '../data/split_group_providers.dart';
import '../domain/split_group.dart';
import '../domain/split_group_repository.dart';
import 'group_add_sheet.dart';
import 'group_bill.dart';
import 'split_widgets.dart';

/// Every bill in a group, newest first, each with what it did to the owner.
class GroupBillsScreen extends StatelessWidget {
  const GroupBillsScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context) => GroupLoader(
    groupId: groupId,
    builder: (group) => _Bills(group: group),
  );
}

enum _BillAction { edit, delete }

class _Bills extends ConsumerWidget {
  const _Bills({required this.group});

  final SplitGroup group;

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    GroupBill bill,
  ) async {
    final action = await showModalBottomSheet<_BillAction>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _BillSheet(group: group, bill: bill),
    );
    if (!context.mounted) return;
    switch (action) {
      case _BillAction.edit:
        await editBill(context, ref, group, bill);
      case _BillAction.delete:
        await _delete(context, ref, bill);
      case null:
    }
  }

  /// Deletes it at once and offers Undo, as a deleted transaction does.
  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    GroupBill bill,
  ) async {
    final repository = ref.read(splitGroupRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    void say(String message, {SnackBarAction? action}) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: action,
          duration: action == null ? const Duration(seconds: 4) : Motion.undo,
          // Screen reader users get as long as they need to reach Undo.
          persist: false,
        ),
      );

    Future<void> restore() async {
      try {
        await repository.saveBill(
          id: bill.id,
          groupId: group.id,
          paidBy: bill.paidBy,
          place: bill.place,
          date: bill.date,
          shares: bill.shares,
          draft: bill.draft,
        );
      } on SplitGroupFailure catch (e) {
        say(e.message);
      }
      container.invalidate(splitGroupsProvider);
    }

    try {
      await repository.deleteBill(bill.id);
    } on SplitGroupFailure catch (e) {
      say(e.message);
      return;
    }
    container.invalidate(splitGroupsProvider);
    final place = bill.place.isEmpty ? 'Bill' : bill.place;
    say(
      'Deleted ${formatMoney(bill.totalCents)} · $place',
      action: SnackBarAction(label: 'Undo', onPressed: restore),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final bills = group.bills.reversed.toList();
    return SplitPage(
      title: 'Bills',
      subtitle: group.name,
      content: [
        const SizedBox(height: 24),
        if (bills.isEmpty)
          Text('No bills yet.', style: Theme.of(context).textTheme.bodyLarge)
        else
          Material(
            color: NightColors.card,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, bill) in bills.indexed)
                  _BillRow(
                    group: group,
                    bill: bill,
                    today: today,
                    last: i == bills.length - 1,
                    onTap: () => _open(context, ref, bill),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// What a bill did to the owner: lent when they fronted it, owed otherwise.
({int cents, String word}) _myPart(SplitGroup group, GroupBill bill) {
  final me = group.me.id;
  final mine = bill.shares[me] ?? 0;
  return bill.paidBy == me
      ? (cents: bill.totalCents - mine, word: 'you lent')
      : (cents: mine, word: 'you owe');
}

class _BillRow extends StatelessWidget {
  const _BillRow({
    required this.group,
    required this.bill,
    required this.today,
    required this.last,
    required this.onTap,
  });

  final SplitGroup group;
  final GroupBill bill;
  final DateTime today;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final part = _myPart(group, bill);
    final payer = personLabel(group, bill.paidBy);
    final place = bill.place.isEmpty ? 'Bill' : bill.place;
    final subtitle =
        '${dayLabel(bill.date, today)} · $payer paid '
        '${formatMoney(bill.totalCents)}';
    return Semantics(
      button: true,
      label: '$place, $subtitle, ${part.word} ${formatMoney(part.cents)}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            border: last
                ? null
                : const Border(bottom: BorderSide(color: NightColors.rule)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place,
                      style: text.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: text.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatMoney(part.cents),
                    style: text.titleMedium?.copyWith(
                      color: bill.paidBy == group.me.id ? AppColors.teal : null,
                    ),
                  ),
                  Text(part.word, style: text.bodySmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One bill: everyone's part. An open group can change or delete it; a
/// settled one is read-only until it's reopened.
class _BillSheet extends StatelessWidget {
  const _BillSheet({required this.group, required this.bill});

  final SplitGroup group;
  final GroupBill bill;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final initials = groupInitials(group);
    final people = [
      for (final (i, p) in group.people.indexed)
        if (bill.shares[p.id] case final cents? when !p.isMe)
          (index: i, name: p.name, cents: cents),
      for (final (i, p) in group.people.indexed)
        if (bill.shares[p.id] case final cents? when p.isMe)
          (index: i, name: 'Your share', cents: cents),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              bill.place.isEmpty ? 'Bill' : bill.place,
              style: text.headlineSmall,
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatMoney(bill.totalCents),
                style: text.displayLarge?.copyWith(color: AppColors.ink),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${personLabel(group, bill.paidBy)} paid.',
              style: text.bodyLarge?.copyWith(
                color: NightColors.note,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 12),
            for (final p in people)
              Container(
                constraints: const BoxConstraints(minHeight: 60),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: NightColors.rule)),
                ),
                child: Row(
                  children: [
                    Face(person: p.index, initials: initials[p.index]),
                    const SizedBox(width: 12),
                    Expanded(
                      child: NameAndAmount(
                        name: p.name,
                        amount: formatMoney(p.cents),
                        nameStyle: text.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (!group.settled) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(context, _BillAction.edit),
                child: const Text('Edit bill'),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.pop(context, _BillAction.delete),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.seal,
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Delete bill'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
