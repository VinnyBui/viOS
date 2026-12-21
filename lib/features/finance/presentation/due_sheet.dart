import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/date_pill.dart' show ordinal;
import '../../../core/widgets/press_scale.dart';
import '../data/finance_providers.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import 'category_style.dart';
import 'month_switcher.dart';
import 'titled_message.dart';

/// The repeats still to log for [month], each with a Log button.
void showDueSheet(BuildContext context, DateTime month) {
  // The screen under the sheet says what was logged once the sheet is gone.
  final messenger = ScaffoldMessenger.of(context);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: NightColors.card,
    builder: (_) => _DueSheet(month: month, messenger: messenger),
  );
}

/// A message about a log: inside the sheet while it's open, else on Home.
/// With [onUndo], it offers to take the entry back.
SnackBar _snackBar(
  String message, {
  required String title,
  required bool persist,
  VoidCallback? onUndo,
  Key? key,
  Animation<double>? animation,
}) => SnackBar(
  key: key,
  animation: animation,
  content: TitledMessage(message, title: title),
  duration: Motion.undo,
  persist: persist,
  // Swiping is for the screen's own snackbars; this one may sit in a sheet.
  dismissDirection: animation == null ? null : DismissDirection.none,
  action: onUndo == null
      ? null
      : SnackBarAction(label: 'Undo', onPressed: onUndo),
);

void _tell(ScaffoldMessengerState messenger, SnackBar bar) {
  if (!messenger.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(bar);
}

String _undoFailed(Object e) =>
    e is FinanceFailure ? e.message : "Couldn't delete it. Try again.";

class _DueSheet extends ConsumerStatefulWidget {
  const _DueSheet({required this.month, required this.messenger});

  final DateTime month;

  /// Home's, for what has to be said after the sheet closes.
  final ScaffoldMessengerState messenger;

  @override
  ConsumerState<_DueSheet> createState() => _DueSheetState();
}

class _DueSheetState extends ConsumerState<_DueSheet> {
  /// Every repeat that has been listed, so a logged row can animate away.
  final _known = <String, RepeatingEntry>{};
  final _saving = <String>{};

  /// Logged from here, ahead of the month reloading.
  final _done = <String>{};

  ({String message, String title, VoidCallback? onUndo, int id})? _bar;
  int _bars = 0;
  Timer? _barTimer;

  @override
  void dispose() {
    _barTimer?.cancel();
    super.dispose();
  }

  void _show(String message, {required String title, VoidCallback? onUndo}) {
    _barTimer?.cancel();
    setState(
      () =>
          _bar = (message: message, title: title, onUndo: onUndo, id: _bars++),
    );
    // Screen reader users get as long as they need to reach Undo.
    if (onUndo != null && MediaQuery.accessibleNavigationOf(context)) return;
    _barTimer = Timer(Motion.undo, _clearBar);
  }

  void _clearBar() {
    _barTimer?.cancel();
    if (mounted) setState(() => _bar = null);
  }

  /// Whether the sheet is still up to show things in.
  bool get _open => mounted && (ModalRoute.of(context)?.isCurrent ?? false);

  Future<void> _log(RepeatingEntry repeat, String title) async {
    if (_done.contains(repeat.id) || !_saving.add(repeat.id)) return;
    setState(() {});
    // Held on to, so a sheet swiped away mid-save still finishes the job.
    final container = ProviderScope.containerOf(context, listen: false);
    final repository = ref.read(financeRepositoryProvider);
    final messenger = widget.messenger;
    final persist = MediaQuery.accessibleNavigationOf(context);
    final today = ref.read(todayProvider);
    final month = widget.month;
    final date = month.year == today.year && month.month == today.month
        ? DateTime(today.year, today.month, today.day)
        : DateTime(month.year, month.month, repeat.dueDay(month));

    final Transaction? entry;
    try {
      entry = await repository.logRepeat(repeat, date, title: title);
    } catch (e) {
      final message = e is FinanceFailure
          ? e.message
          : "Couldn't log $title. Try again.";
      _saving.remove(repeat.id);
      if (_open) {
        _show(message, title: title);
      } else {
        _tell(messenger, _snackBar(message, title: title, persist: false));
      }
      return;
    }

    _saving.remove(repeat.id);
    final left = !mounted
        ? 0
        : ref
                  .read(financeMonthProvider(month))
                  .value
                  ?.dueRepeats(today)
                  .where((r) => r.id != repeat.id && !_done.contains(r.id))
                  .length ??
              0;
    final stays = _open && left > 0;
    final closes = _open && left == 0;
    if (mounted) setState(() => _done.add(repeat.id));
    container.invalidate(financeMonthProvider);
    if (closes && mounted) Navigator.of(context).pop();

    // Null: the month already had it, so there's nothing to say or take back.
    if (entry == null) return;
    final logged = entry;
    final message = 'Logged ${formatMoney(logged.amountCents)} · $title';
    if (stays) {
      _show(
        message,
        title: title,
        onUndo: () => _undo(repeat.id, logged, title),
      );
    } else {
      _tell(
        messenger,
        _snackBar(
          message,
          title: title,
          persist: persist,
          onUndo: () async {
            try {
              await repository.deleteTransaction(logged.id);
            } catch (e) {
              _tell(
                messenger,
                _snackBar(_undoFailed(e), title: title, persist: false),
              );
              return;
            }
            container.invalidate(financeMonthProvider);
          },
        ),
      );
    }
  }

  Future<void> _undo(
    String repeatingId,
    Transaction entry,
    String title,
  ) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = widget.messenger;
    _clearBar();
    try {
      await ref.read(financeRepositoryProvider).deleteTransaction(entry.id);
    } catch (e) {
      if (_open) {
        _show(_undoFailed(e), title: title);
      } else {
        _tell(
          messenger,
          _snackBar(_undoFailed(e), title: title, persist: false),
        );
      }
      return;
    }
    if (mounted) setState(() => _done.remove(repeatingId));
    container.invalidate(financeMonthProvider);
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(financeMonthProvider(widget.month)).value;
    if (data == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final today = ref.watch(todayProvider);
    final past = widget.month.isBefore(DateTime(today.year, today.month));
    final due = data.dueRepeats(today);
    for (final r in due) {
      _known[r.id] = r;
    }
    final dueIds = {for (final r in due) r.id};
    bool shown(RepeatingEntry r) =>
        dueIds.contains(r.id) && !_done.contains(r.id);
    final rows = _known.values.toList()
      ..sort((a, b) {
        final byDay = a.dueDay(widget.month) - b.dueDay(widget.month);
        if (byDay != 0) return byDay;
        return data
            .repeatTitle(a)
            .toLowerCase()
            .compareTo(data.repeatTitle(b).toLowerCase());
      });
    final first = rows.where(shown).firstOrNull?.id;
    final colors = CategoryColors(data.categories);
    final name = monthLong(widget.month);
    final bar = _bar;
    final reduced = Motion.reduced(context);

    // Clear of the system's gesture bar.
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      past ? 'Not logged in $name' : 'Due in $name',
                      style: theme.textTheme.headlineSmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final r in rows)
                    if (data.category(r.categoryId) case final c?)
                      _Leaving(
                        key: ValueKey(r.id),
                        shown: shown(r),
                        child: _Row(
                          ruled: r.id != first,
                          category: c,
                          color: colors.of(c),
                          title: data.repeatTitle(r),
                          when: past
                              ? 'Not logged'
                              : '${c.group == BudgetGroup.income ? 'Expected' : 'Due'}'
                                    ' the ${ordinal(r.dueDay(widget.month))}',
                          amount: formatMoney(r.amountCents),
                          onLog: _saving.contains(r.id)
                              ? null
                              : () => _log(r, data.repeatTitle(r)),
                        ),
                      ),
                ],
              ),
            ),
          ),
          // Takes its own room under the list, so it never covers a Log button.
          AnimatedSwitcher(
            duration: Motion.medium,
            reverseDuration: Motion.fast,
            switchInCurve: Motion.easeOut,
            switchOutCurve: Motion.easeOut,
            transitionBuilder: (child, animation) {
              final faded = FadeTransition(opacity: animation, child: child);
              return reduced
                  ? faded
                  : SizeTransition(sizeFactor: animation, child: faded);
            },
            layoutBuilder: (current, previous) =>
                current ?? previous.lastOrNull ?? const SizedBox.shrink(),
            child: bar == null
                ? null
                : _snackBar(
                    bar.message,
                    title: bar.title,
                    key: ValueKey(bar.id),
                    persist: false,
                    onUndo: bar.onUndo,
                    animation: kAlwaysCompleteAnimation,
                  ),
          ),
        ],
      ),
    );
  }
}

/// Fades and closes up when [shown] turns off; only fades under reduced
/// motion.
class _Leaving extends StatefulWidget {
  const _Leaving({super.key, required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  State<_Leaving> createState() => _LeavingState();
}

class _LeavingState extends State<_Leaving>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.medium,
    reverseDuration: Motion.fast,
    value: widget.shown ? 1 : 0,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Motion.easeOut,
    reverseCurve: Motion.easeOut.flipped,
  );

  @override
  void didUpdateWidget(_Leaving old) {
    super.didUpdateWidget(old);
    if (widget.shown == old.shown) return;
    widget.shown ? _controller.forward() : _controller.reverse();
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        if (!widget.shown && _controller.isDismissed) {
          return const SizedBox.shrink();
        }
        final faded = FadeTransition(opacity: _curve, child: child);
        return IgnorePointer(
          ignoring: !widget.shown,
          child: ExcludeSemantics(
            excluding: !widget.shown,
            child: reduced
                ? faded
                : SizeTransition(sizeFactor: _curve, child: faded),
          ),
        );
      },
      child: widget.child,
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.ruled,
    required this.category,
    required this.color,
    required this.title,
    required this.when,
    required this.amount,
    required this.onLog,
  });

  /// A hairline above every row but the first.
  final bool ruled;
  final Category category;
  final Color color;
  final String title, when, amount;

  /// Null while this row is saving.
  final VoidCallback? onLog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: ruled
            ? const Border(top: BorderSide(color: NightColors.rule))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final text = theme.textTheme;
            final scaler = MediaQuery.textScalerOf(context);
            double widthOf(String words, TextStyle? style) {
              final painter = TextPainter(
                text: TextSpan(text: words, style: style),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: 1,
              )..layout();
              final width = painter.width;
              painter.dispose();
              return width;
            }

            final meta = '${category.name} · $when';
            final amountWidth = widthOf(amount, text.titleMedium);
            final share = constraints.maxWidth * 0.4;
            // The tile, both gaps and whatever the right-hand column takes.
            final room =
                constraints.maxWidth -
                64 -
                math.min(
                  share,
                  math.max(amountWidth, widthOf('Log', text.labelLarge) + 40),
                );
            bool breaks(String words, TextStyle? style) =>
                words.split(' ').any((word) => widthOf(word, style) > room);
            // Beside a big amount at large text the words would break in
            // the middle, so the amount and Log move under them.
            final stacked =
                amountWidth > share ||
                breaks(title, text.bodyLarge) ||
                breaks(meta, text.bodySmall);

            // Never cut short: shrinks to fit instead.
            final total = FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(amount, style: text.titleMedium),
            );
            final log = Semantics(
              label: 'Log $title, $amount',
              button: true,
              enabled: onLog != null,
              onTap: onLog,
              excludeSemantics: true,
              child: PressScale(
                child: TextButton(
                  onPressed: onLog,
                  style: TextButton.styleFrom(
                    backgroundColor: NightColors.rule,
                    disabledBackgroundColor: NightColors.rule,
                    foregroundColor: AppColors.ink,
                    disabledForegroundColor: AppColors.inkMuted,
                    textStyle: text.labelLarge,
                    minimumSize: const Size(48, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    visualDensity: VisualDensity.standard,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text('Log'),
                ),
              ),
            );

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconTile(
                  color: color,
                  icon: categoryIcon(category.icon),
                  iconColor: AppColors.ink,
                  size: 40,
                  outlined: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MergeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: text.bodyLarge),
                            Text(
                              meta,
                              style: text.bodySmall?.copyWith(
                                color: AppColors.inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (stacked) ...[const SizedBox(height: 4), total, log],
                    ],
                  ),
                ),
                if (!stacked) ...[
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: share),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [total, log],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
