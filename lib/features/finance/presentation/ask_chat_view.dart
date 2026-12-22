import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/finance_providers.dart';
import '../domain/ask.dart';
import '../domain/finance_month.dart';
import '../domain/money.dart';
import 'analytics_widgets.dart';
import 'ask_box.dart';
import 'ask_chat.dart';
import 'delete_entry.dart';

const _shown = 5;

class AskChatView extends ConsumerStatefulWidget {
  const AskChatView({
    super.key,
    required this.controller,
    required this.focus,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final ValueChanged<String> onSend;

  @override
  ConsumerState<AskChatView> createState() => _AskChatViewState();
}

class _AskChatViewState extends ConsumerState<AskChatView> {
  final _latest = GlobalKey();

  @override
  void initState() {
    super.initState();
    _showLatest(animate: false);
  }

  void _showLatest({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final latest = _latest.currentContext;
      if (!mounted || latest == null) return;
      Scrollable.ensureVisible(
        latest,
        duration: !animate || Motion.reduced(context)
            ? Duration.zero
            : Motion.medium,
        curve: Motion.easeInOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(askChatProvider.select((c) => c.turns.length), (_, _) {
      _showLatest();
    });
    ref.listen(askChatProvider.select((c) => c.sending), (was, sending) {
      if (!sending) _showLatest();
    });
    final chat = ref.watch(askChatProvider);
    final error = chat.error;
    final limited =
        error == AskError.dailyLimit || error == AskError.monthlyLimit;
    return LayoutBuilder(
      builder: (context, available) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  color: AppColors.ink,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: ref.read(askChatProvider.notifier).close,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Ask',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, turn) in chat.turns.indexed)
                    Padding(
                      key: i == chat.turns.length - 1 ? _latest : null,
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 24),
                      child: _Turn(index: i, turn: turn),
                    ),
                ],
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: available.maxHeight * 0.55),
            child: SingleChildScrollView(
              reverse: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null)
                    _Notice(message: error.message, isError: !limited),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: AskField(
                      controller: widget.controller,
                      focus: widget.focus,
                      hint: limited
                          ? 'Ask'
                          : chat.turns.isEmpty
                          ? 'Ask about your money'
                          : 'Ask a follow-up',
                      failed: error != null && !limited,
                      onSend: chat.sending ? null : widget.onSend,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.seal : AppColors.inkSoft;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isError) ...[
              Icon(Icons.error_outline, size: 18, color: color),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Turn extends ConsumerWidget {
  const _Turn({required this.index, required this.turn});

  final int index;
  final AskTurn turn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final answer = turn.answer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FractionallySizedBox(
            widthFactor: 0.85,
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: NightColors.rule,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(turn.question, style: text.bodyLarge),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (answer == null)
          const _Looking()
        else ...[
          Semantics(
            liveRegion: true,
            child: Text(answer.text, style: text.bodyLarge),
          ),
          _Results(index: index, turn: turn),
        ],
      ],
    );
  }
}

class _Looking extends StatelessWidget {
  const _Looking();

  static const _label = 'Looking through your entries';

  @override
  Widget build(BuildContext context) {
    Widget line(double width) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: width,
      child: const SkeletonBox(height: 16),
    );
    const row = SkeletonBox(height: 56);
    return Skeleton(
      label: _label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _label,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppColors.inkSoft),
          ),
          const SizedBox(height: 12),
          line(0.9),
          const SizedBox(height: 12),
          line(0.65),
          const SizedBox(height: 24),
          row,
          const SizedBox(height: 12),
          row,
          const SizedBox(height: 12),
          row,
        ],
      ),
    );
  }
}

class _Results extends ConsumerWidget {
  const _Results({required this.index, required this.turn});

  final int index;
  final AskTurn turn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final answer = turn.answer!;
    final deleted = ref.watch(askChatProvider.select((c) => c.deleted));
    final results = [
      for (final r in answer.results)
        if (r is! AskEntry || !deleted.contains(r.transaction.id)) r,
    ];
    if (results.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (answer.match == AskMatch.closest)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              'Closest matches',
              style: theme.textTheme.labelLarge?.copyWith(
                color: AppColors.inkSoft,
              ),
            ),
          )
        else
          const SizedBox(height: 8),
        for (final r in turn.expanded ? results : results.take(_shown))
          switch (r) {
            AskEntry() => _EntryRow(key: ValueKey(r.transaction.id), entry: r),
            AskSplit() => _SplitRow(key: ValueKey(r.billId), split: r),
          },
        if (results.length > _shown)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () =>
                  ref.read(askChatProvider.notifier).toggleExpanded(index),
              child: Text(
                turn.expanded ? 'Show less' : 'Show all ${results.length}',
              ),
            ),
          ),
      ],
    );
  }
}

String _day(DateTime d, DateTime today) =>
    d.year == today.year ? shortDay(d) : '${shortDay(d)} ${d.year}';

class _EntryRow extends ConsumerWidget {
  const _EntryRow({super.key, required this.entry});

  final AskEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var t = entry.transaction;
    var category = entry.category.name;
    // The answer holds the entry as it was; show it as it is now. The history
    // covers six months, so an older one that was opened is read by its month.
    final history = ref.watch(spendingHistoryProvider).value;
    var current = history?.entries.where((e) => e.id == t.id).firstOrNull;
    if (current != null) {
      category = history!.categories[current.categoryId]?.name ?? category;
    } else if (ref.watch(
      askChatProvider.select((c) => c.opened.contains(t.id)),
    )) {
      final month = ref
          .watch(financeMonthProvider(DateTime(t.date.year, t.date.month)))
          .value;
      current = month?.transactions.where((e) => e.id == t.id).firstOrNull;
      if (current != null) {
        category = month!.category(current.categoryId)?.name ?? category;
      }
    }
    t = current ?? t;

    final place = t.location?.trim() ?? '';
    final note = t.note.trim();
    return AmountRow(
      title: place.isNotEmpty ? place : category,
      titleWeight: FontWeight.w500,
      subtitle: [
        _day(t.date, ref.watch(todayProvider)),
        if (place.isEmpty && note.isNotEmpty) note,
      ].join(' · '),
      below: _MatchedItem.of(entry.matchedItem),
      cents: t.amountCents,
      minHeight: 64,
      onTap: () => _open(context, ref, t, category),
    );
  }

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    Transaction t,
    String category,
  ) async {
    final chat = ref.read(askChatProvider.notifier);
    chat.markOpened(t.id);
    final deleted = await context.push<Transaction>(Routes.entry, extra: t);
    if (deleted == null || !context.mounted) return;
    await deleteEntry(
      context,
      deleted,
      categoryName: category,
      hide: () => chat.hide(deleted.id),
      unhide: () => chat.unhide(deleted.id),
    );
  }
}

class _SplitRow extends ConsumerWidget {
  const _SplitRow({super.key, required this.split});

  final AskSplit split;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AmountRow(
      title: split.place.isEmpty ? 'Split bill' : split.place,
      titleWeight: FontWeight.w500,
      subtitle:
          '${_day(split.date, ref.watch(todayProvider))} · your share of '
          '${formatMoney(split.billTotalCents)} · Split only',
      below: _MatchedItem.of(split.matchedItem),
      cents: split.myShareCents,
      minHeight: 64,
      onTap: () => context.push(Routes.splitGroup(split.groupId)),
    );
  }
}

class _MatchedItem extends StatelessWidget {
  const _MatchedItem(this.item);

  static Widget? of(String? item) => item == null ? null : _MatchedItem(item);

  final String item;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      'Receipt item: $item',
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: NightColors.note),
    ),
  );
}
