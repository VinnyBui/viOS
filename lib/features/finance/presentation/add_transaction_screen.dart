import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/cobalt.dart';
import '../../../core/widgets/press_scale.dart';
import '../../../core/widgets/skeleton.dart';
import '../../fitness/domain/fitness.dart' show newId;
import '../data/finance_providers.dart';
import '../domain/amount_entry.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import 'category_style.dart';
import 'every_month_row.dart';
import 'month_switcher.dart';
import 'waiting_month.dart';

/// Log one transaction, or several in a row: the amount on the keypad, one
/// category card, and the day and note as chips. Tapping the card swaps
/// the keypad for every category, in sections by group.
class AddTransactionScreen extends ConsumerStatefulWidget {
  const AddTransactionScreen({super.key, this.initialCategoryId, this.prefill});

  /// The category Home was filtered to, if any; the entry starts on it.
  final String? initialCategoryId;

  /// An entry worked out elsewhere, like the owner's share of a split bill.
  /// Saving it goes back Home, unless it says it wants to hear of the save.
  final EntryPrefill? prefill;

  @override
  ConsumerState<AddTransactionScreen> createState() =>
      _AddTransactionScreenState();
}

class EntryPrefill {
  const EntryPrefill({
    required this.amountCents,
    this.note = '',
    this.location = '',
    this.items = const [],
    this.splitBillId,
    this.onSaved,
  });

  /// Set when the screen behind must stay: saving returns to it. Called once
  /// the entry is saved, even if this screen was closed meanwhile.
  final VoidCallback? onSaved;

  final int amountCents;
  final String note, location;

  /// The split's items and its saved group bill, kept with the entry.
  final List<ReceiptLine> items;
  final String? splitBillId;
}

class _AddTransactionScreenState extends ConsumerState<AddTransactionScreen> {
  late var _amount = switch (widget.prefill) {
    final p? when p.amountCents > 0 && p.amountCents <= AmountEntry.maxCents =>
      AmountEntry(moneyInput(p.amountCents)),
    _ => const AmountEntry(),
  };
  String? _categoryId;
  late DateTime _date;

  String? _categoryName;

  /// The categories last shown, kept while another month's load.
  FinanceMonth? _shown;
  late var _note = widget.prefill?.note.trim() ?? '';
  late var _location = widget.prefill?.location.trim() ?? '';
  var _everyMonth = false;

  /// Saved with the next entry only.
  late var _items = widget.prefill?.items ?? const <ReceiptLine>[];
  late var _splitBillId = widget.prefill?.splitBillId;
  var _picking = false;
  var _saving = false;

  /// The spinner waits for [_slow]: a save kept on the phone is done long
  /// before, so it never flashes.
  var _spinning = false;
  Timer? _slow;

  /// Kept across failed tries, so a retry can't log the entry twice.
  var _entryId = newId();

  /// An earlier try at this entry may have landed, on another day.
  var _failedBefore = false;
  var _prefillSaved = false;

  /// Keys the amount refused (past the cap, a third decimal); each one
  /// shakes it.
  var _rejections = 0;

  /// Not a snackbar: it would sit over the buttons, right where the next tap
  /// goes.
  ({String text, bool error})? _status;
  Timer? _statusTimer;

  DateTime get _today {
    final t = ref.read(todayProvider);
    return DateTime(t.year, t.month, t.day);
  }

  /// Today, or the last day of a past month being viewed. A split's share
  /// is always today's.
  @override
  void initState() {
    super.initState();
    final viewed = ref.read(viewedMonthProvider);
    _date =
        widget.prefill == null && viewed.isBefore(ref.read(thisMonthProvider))
        ? DateTime(viewed.year, viewed.month + 1, 0)
        : _today;
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _slow?.cancel();
    super.dispose();
  }

  /// Home's filter, then the last category saved, then the category of the
  /// entry logged last, then the first expense category.
  Category? _category(FinanceMonth month) {
    for (final id in [
      _categoryId,
      widget.initialCategoryId,
      ref.read(lastCategoryProvider),
      month.lastLogged?.categoryId,
    ]) {
      final c = id == null ? null : month.category(id);
      if (c != null) return c;
    }
    return month.expenses.firstOrNull ?? month.categories.firstOrNull;
  }

  void _press(String key) => _apply(_amount.press(key));

  void _backspace() => _apply(_amount.backspace());

  /// AmountEntry hands back itself when it refuses a key.
  void _apply(AmountEntry next) {
    if (identical(next, _amount)) {
      HapticFeedback.mediumImpact();
      setState(() => _rejections++);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _amount = next);
  }

  Future<void> _pickDay() async {
    final today = _today;
    // Whatever is on screen now counts as picked, so a day in another month
    // can't quietly swap it.
    if (_shown case final shown?) {
      if (_categoryId == null || shown.category(_categoryId!) != null) {
        final c = _category(shown);
        _categoryId = c?.id;
        _categoryName = c?.name;
      }
    }
    // Never later than the day shown, however old the month being added to.
    final limit = DateTime(today.year - 2, today.month, today.day);
    final month = DateTime(_date.year, _date.month);
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => DayDialog(
        initial: _date,
        first: month.isBefore(limit) ? month : limit,
        last: today,
      ),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _editDetails() async {
    // The sheet reports every keystroke, so swiping it away keeps what was
    // typed.
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => DetailsSheet(
        location: _location,
        note: _note,
        everyMonth: _everyMonth,
        onEveryMonth: (on) => setState(() => _everyMonth = on),
        onChanged: (location, note) => setState(() {
          _location = location.trim();
          _note = note.trim();
        }),
      ),
    );
  }

  Future<void> _save(Category category, {required bool another}) async {
    final cents = _amount.cents;
    if (_saving || cents <= 0) return;
    _statusTimer?.cancel();
    _saving = true;
    _slow = Timer(Motion.fast, () => setState(() => _spinning = true));
    setState(() => _status = null);
    // Read up front: the screen can be closed while it saves.
    final container = ProviderScope.containerOf(context, listen: false);
    final everyMonth = _everyMonth;
    // Only the prefilled entry counts, not ones added after it.
    final onSaved = _prefillSaved ? null : widget.prefill?.onSaved;
    try {
      await ref
          .read(financeRepositoryProvider)
          .addTransaction(
            id: _entryId,
            categoryId: category.id,
            amountCents: cents,
            date: _date,
            note: _note,
            location: _location.isEmpty ? null : _location,
            everyMonth: everyMonth,
            items: _items,
            splitBillId: _splitBillId,
          );
    } catch (e) {
      _slow?.cancel();
      _failedBefore = true;
      if (!mounted) return;
      setState(() {
        _saving = _spinning = false;
        _status = (
          text: e is FinanceFailure
              ? e.message
              : "Couldn't save it. Try again.",
          error: true,
        );
      });
      return;
    }

    _slow?.cancel();
    container.read(lastCategoryProvider.notifier).choose(category.id);
    // Home and any open month refresh from the server. A new repeat shows
    // in every month.
    container.invalidate(
      everyMonth || _failedBefore
          ? financeMonthProvider
          : financeMonthProvider(DateTime(_date.year, _date.month)),
    );
    _prefillSaved = true;
    onSaved?.call();
    if (!mounted) return;
    if (!another) {
      // A split's share is the end of a split with no group: back Home,
      // which drops the split's screens too.
      if (widget.prefill != null && widget.prefill!.onSaved == null) {
        context.go(Routes.finance);
      } else {
        Navigator.of(context).pop();
      }
      return;
    }
    // Same category and day: catching up is usually a run of similar
    // entries. Only what changes every time is cleared.
    setState(() {
      _saving = _spinning = false;
      _entryId = newId();
      _failedBefore = false;
      _amount = const AmountEntry();
      _note = '';
      _location = '';
      _everyMonth = false;
      _items = const [];
      _splitBillId = null;
      _status = (
        text: 'Saved ${formatMoney(cents)} · ${category.name}',
        error: false,
      );
    });
    _statusTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _status = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final thisMonth = DateTime(today.year, today.month);
    // The categories and what's left of them follow the day picked. A day
    // before the first budget has none, so it borrows this month's.
    var wanted = DateTime(_date.year, _date.month);
    var data = ref.watchMonth(wanted);
    if (data.value?.categories.isEmpty ?? false) {
      wanted = thisMonth;
      data = ref.watchMonth(wanted);
    }
    // Keep showing the last good month while a save or a new day loads, but
    // never save against it.
    final month = _shown = data.value ?? _shown;
    final category = month == null ? null : _category(month);
    final loaded = data.value != null;
    final missing =
        loaded &&
        _categoryId != null &&
        data.value!.category(_categoryId!) == null;
    final failed = !loaded && data.hasError && !data.isLoading;

    final Widget body;
    if (month == null || failed) {
      body = switch (data) {
        // A retry shows the skeleton, so the tap visibly did something.
        AsyncValue(:final error?, isLoading: false) => _LoadError(
          message: error is FinanceFailure
              ? error.message
              : "Couldn't load your categories. Try again.",
          onRetry: () => ref.invalidate(financeMonthProvider(wanted)),
        ),
        _ => _LoadingEntry(
          amount: _amount,
          rejections: _rejections,
          onKey: _press,
          onBackspace: _backspace,
          onRetry: () => ref.invalidate(financeMonthProvider(wanted)),
        ),
      };
    } else if (category == null) {
      body = const _LoadError(message: 'Set up a budget to log entries.');
    } else {
      body = _EntryBody(
        month: month,
        category: category,
        colors: CategoryColors(month.categories),
        amount: _amount,
        rejections: _rejections,
        sameMonth:
            _date.year == month.month.year && _date.month == month.month.month,
        period: month.month.isBefore(thisMonth)
            ? 'in ${monthLong(month.month)}'
            : 'this month',
        picking: _picking,
        onTogglePicker: () => setState(() => _picking = !_picking),
        onPick: (c) => setState(() {
          _categoryId = c.id;
          _categoryName = c.name;
          _picking = false;
        }),
        onKey: _press,
        onBackspace: _backspace,
        status: missing
            ? (
                text:
                    "${_categoryName ?? 'That category'} isn't in "
                    "${monthLong(wanted)}'s budget. Pick another.",
                error: true,
              )
            : _status,
        saving: _spinning,
        onSave: _amount.cents == 0 || !loaded || missing
            ? null
            : (another) => _save(category, another: another),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        // Back closes the category grid before it leaves the screen.
        canPop: !_picking,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _picking = false);
        },
        child: Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Header(),
                _ContextChips(
                  day: dayLabel(_date, today),
                  filled:
                      (_location.isEmpty ? 0 : 1) +
                      (_note.isEmpty ? 0 : 1) +
                      (_everyMonth ? 1 : 0),
                  onDay: _pickDay,
                  onDetails: _editDetails,
                ),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'New entry',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: AppColors.ink),
            ),
          ),
          IconButton(
            tooltip: 'Close',
            color: AppColors.ink,
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}

/// The day and one Details chip (location and note, rarely needed), as
/// quiet chips that share a single row.
class _ContextChips extends StatelessWidget {
  const _ContextChips({
    required this.day,
    required this.filled,
    required this.onDay,
    required this.onDetails,
  });

  final String day;

  final int filled;
  final VoidCallback onDay, onDetails;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Wrap(
        spacing: 8,
        children: [
          _Chip(
            icon: Icons.calendar_today_outlined,
            label: day,
            semantics: 'Date, $day. Change',
            trailing: Icons.expand_more,
            onTap: onDay,
          ),
          _Chip(
            icon: Icons.notes,
            label: 'Details',
            semantics: filled == 0
                ? 'Add a location or note'
                : 'Details, $filled added. Edit',
            count: filled,
            onTap: onDetails,
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.label,
    required this.semantics,
    required this.onTap,
    this.trailing,
    this.count = 0,
  });

  final IconData icon;
  final IconData? trailing;
  final String label, semantics;
  final VoidCallback onTap;

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: PressScale(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9999),
          // A 48dp target around a 40dp chip.
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Container(
              constraints: const BoxConstraints(minHeight: 40, maxWidth: 220),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: NightColors.card,
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: AppColors.inkSoft),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  // The badge fades in and the chip grows to fit it; under
                  // reduced motion it only fades.
                  AnimatedSwitcher(
                    duration: Motion.fast,
                    switchInCurve: Motion.easeOut,
                    transitionBuilder: (child, animation) {
                      final fade = FadeTransition(
                        opacity: animation,
                        child: child,
                      );
                      return Motion.reduced(context)
                          ? fade
                          : SizeTransition(
                              sizeFactor: animation,
                              axis: Axis.horizontal,
                              alignment: Alignment.centerLeft,
                              child: fade,
                            );
                    },
                    child: count == 0
                        ? const SizedBox.shrink(key: ValueKey(0))
                        : Row(
                            key: ValueKey(count),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(width: 8),
                              Container(
                                constraints: const BoxConstraints(minWidth: 20),
                                height: 20,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: NightColors.rule,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$count',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 4),
                    Icon(trailing, size: 18, color: AppColors.inkSoft),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EntryBody extends StatelessWidget {
  const _EntryBody({
    required this.month,
    required this.category,
    required this.colors,
    required this.amount,
    required this.rejections,
    required this.sameMonth,
    required this.period,
    required this.picking,
    required this.onTogglePicker,
    required this.onPick,
    required this.onKey,
    required this.onBackspace,
    required this.status,
    required this.saving,
    required this.onSave,
  });

  final FinanceMonth month;
  final Category category;
  final CategoryColors colors;
  final AmountEntry amount;
  final int rejections;
  final bool sameMonth, picking, saving;

  /// "this month", or "in October" for a past month's numbers.
  final String period;
  final VoidCallback onTogglePicker, onBackspace;
  final ValueChanged<Category> onPick;
  final ValueChanged<String> onKey;
  final ({String text, bool error})? status;

  final ValueChanged<bool>? onSave;

  @override
  Widget build(BuildContext context) {
    final (subtitle, over) = cardSubtitle(
      month,
      category,
      amount.cents,
      sameMonth: sameMonth,
      period: period,
    );
    final amountLine = _AmountLine(amount: amount, rejections: rejections);
    final statusLine = _StatusLine(status: status);

    final card = _CategoryCard(
      category: category,
      color: colors.of(category),
      subtitle: subtitle,
      over: over,
      open: picking,
      onTap: onTogglePicker,
    );
    final footer = [
      // The line opens smoothly; under reduced motion it just appears.
      if (Motion.reduced(context))
        statusLine
      else
        AnimatedSize(
          duration: Motion.fast,
          curve: Motion.easeOut,
          alignment: Alignment.topCenter,
          child: statusLine,
        ),
      _SaveButtons(saving: saving, onSave: onSave),
    ];

    // The keypad and the grid cross-fade rather than jump; under reduced
    // motion only the fade stays.
    return AnimatedSwitcher(
      duration: Motion.medium,
      // The old layout clears first, so two amounts never linger.
      reverseDuration: Motion.fast,
      switchInCurve: Motion.easeOut,
      switchOutCurve: Motion.easeOut,
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      transitionBuilder: (child, animation) {
        final faded = FadeTransition(opacity: animation, child: child);
        if (Motion.reduced(context)) return faded;
        return SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.02),
            end: Offset.zero,
          ).animate(animation),
          child: faded,
        );
      },
      child: KeyedSubtree(
        key: ValueKey(picking),
        child: _layout(context, amountLine, card, footer),
      ),
    );
  }

  Widget _layout(
    BuildContext context,
    Widget amountLine,
    Widget card,
    List<Widget> footer,
  ) {
    // Picking: the amount steps back and the grid scrolls on its own.
    if (picking) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: amountLine,
          ),
          card,
          Expanded(
            child: CategoryGrid(
              month: month,
              colors: colors,
              selectedId: category.id,
              onPick: onPick,
            ),
          ),
          ...footer,
        ],
      );
    }

    return _KeypadLayout(
      amountLine: amountLine,
      card: card,
      keypad: _Keypad(onKey: onKey, onBackspace: onBackspace),
      footer: footer,
    );
  }
}

/// The amount centred in whatever space the keypad leaves. At large text
/// or on a small screen the whole entry scrolls rather than overflow.
class _KeypadLayout extends StatelessWidget {
  const _KeypadLayout({
    required this.amountLine,
    required this.card,
    required this.keypad,
    required this.footer,
  });

  final Widget amountLine, card, keypad;
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox.shrink(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: amountLine,
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [card, const SizedBox(height: 8), keypad, ...footer],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The entry while the categories load. The amount and keypad don't need
/// them, so they work already; only the category card waits, as a block,
/// and Save stays off until it's there.
class _LoadingEntry extends StatelessWidget {
  const _LoadingEntry({
    required this.amount,
    required this.rejections,
    required this.onKey,
    required this.onBackspace,
    required this.onRetry,
  });

  final AmountEntry amount;
  final int rejections;
  final ValueChanged<String> onKey;
  final VoidCallback onBackspace, onRetry;

  @override
  Widget build(BuildContext context) {
    return _KeypadLayout(
      amountLine: _AmountLine(amount: amount, rejections: rejections),
      card: _CategoryCardSkeleton(onRetry: onRetry),
      keypad: _Keypad(onKey: onKey, onBackspace: onBackspace),
      footer: const [
        _StatusLine(status: null),
        _SaveButtons(saving: false, onSave: null),
      ],
    );
  }
}

/// A [_CategoryCard] while loading: the tile, the name, the line and the
/// Change chip.
class _CategoryCardSkeleton extends StatelessWidget {
  const _CategoryCardSkeleton({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Skeleton(
        label: 'Loading your categories',
        onRetry: onRetry,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: BoxDecoration(
            color: NightColors.card,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const SkeletonBox(
                width: 40,
                height: 40,
                radius: 12,
                color: NightColors.rule,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonText(
                      style: text.titleMedium,
                      width: 90,
                      color: NightColors.rule,
                    ),
                    SkeletonText(
                      style: text.bodySmall,
                      width: 124,
                      color: NightColors.rule,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const SkeletonBox(
                width: 76,
                height: 32,
                radius: 9999,
                color: NightColors.rule,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An entry dated in another month doesn't change this month's numbers.
@visibleForTesting
(String, bool) cardSubtitle(
  FinanceMonth month,
  Category c,
  int amountCents, {
  bool sameMonth = true,
  String period = 'this month',
}) {
  final pending = sameMonth ? amountCents : 0;
  final after = pending > 0 ? ' after this' : ' $period';
  if (c.group == BudgetGroup.income) {
    final received = month.spentCents(c.id) + pending;
    return ('${formatMoney(received)} in$after', false);
  }
  final left = c.budgetCents - month.spentCents(c.id) - pending;
  return left < 0
      ? ('${formatMoney(-left)} over$after', true)
      : ('${formatMoney(left)} left$after', false);
}

/// The newest digit rises into place; a key that can't be taken shakes it.
class _AmountLine extends StatefulWidget {
  const _AmountLine({required this.amount, required this.rejections});

  final AmountEntry amount;

  final int rejections;

  @override
  State<_AmountLine> createState() => _AmountLineState();
}

class _AmountLineState extends State<_AmountLine>
    with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(vsync: this, duration: Motion.shake);
  var _grew = false;

  @override
  void didUpdateWidget(_AmountLine old) {
    super.didUpdateWidget(old);
    _grew = widget.amount.text.length > old.amount.text.length;
    // Reduced motion: the haptic alone says no.
    if (widget.rejections != old.rejections && !Motion.reduced(context)) {
      _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amount = widget.amount;
    final color = amount.isEmpty ? AppColors.inkMuted : AppColors.ink;
    final digits = theme.textTheme.displayLarge?.copyWith(
      fontSize: AppFonts.entrySize,
      letterSpacing: AppFonts.entryTracking,
      color: color,
    );
    final display = amount.display;
    final head = display.substring(0, display.length - 1);
    final tail = display.substring(display.length - 1);

    return Semantics(
      label: 'Amount',
      value: formatMoney(amount.cents),
      liveRegion: true,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _shake,
        builder: (context, child) => Transform.translate(
          offset: Offset(
            math.sin(_shake.value * math.pi * 6) * 10 * (1 - _shake.value),
            0,
          ),
          child: child,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          // Never cut an amount: shrink it to fit instead.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, right: 2),
                  child: Text(
                    '\$',
                    softWrap: false,
                    style: theme.textTheme.displaySmall?.copyWith(color: color),
                  ),
                ),
                if (head.isNotEmpty) Text(head, softWrap: false, style: digits),
                _RisingChar(
                  // A new key only when a digit was added, so deleting
                  // and refused keys don't replay the entrance.
                  key: _grew ? ValueKey(amount.text) : const ValueKey('still'),
                  animate: _grew,
                  child: Text(tail, softWrap: false, style: digits),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small, because it plays on every key; unhurried, to match Family's feel.
class _RisingChar extends StatefulWidget {
  const _RisingChar({super.key, required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  State<_RisingChar> createState() => _RisingCharState();
}

class _RisingCharState extends State<_RisingChar>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.medium,
    value: widget.animate ? 0 : 1,
  )..forward();
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Motion.easeOut,
  );

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final faded = FadeTransition(opacity: _curve, child: widget.child);
    if (Motion.reduced(context)) return faded;
    return SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.08),
        end: Offset.zero,
      ).animate(_curve),
      child: faded,
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.color,
    required this.subtitle,
    required this.over,
    required this.open,
    required this.onTap,
  });

  final Category category;
  final Color color;
  final String subtitle;
  final bool over, open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Semantics(
        button: true,
        expanded: open,
        label: 'Category, ${category.name}, $subtitle',
        hint: open ? 'Closes the categories' : 'Shows all categories',
        excludeSemantics: true,
        child: PressScale(
          child: CobaltCard(
            padding: EdgeInsets.zero,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(14),
                child: AnimatedContainer(
                  duration: Motion.fast,
                  curve: Motion.easeOut,
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      width: 2,
                      color: open ? AppColors.ink : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      IconTile(
                        color: color,
                        icon: categoryIcon(category.icon),
                        iconColor: AppColors.ink,
                        size: 40,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              category.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: AppColors.ink,
                              ),
                            ),
                            Text(
                              subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: over
                                    ? AppColors.seal
                                    : AppColors.inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // At large text the chip shrinks before the name does.
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 96),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Container(
                            height: 32,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: NightColors.lightDeep,
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  open ? 'Done' : 'Change',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: AppColors.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (open) ...[
                                  const SizedBox(width: 2),
                                  const Icon(
                                    Icons.expand_less,
                                    size: 18,
                                    color: AppColors.ink,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CategoryGrid extends StatelessWidget {
  const CategoryGrid({
    super.key,
    required this.month,
    required this.colors,
    required this.selectedId,
    required this.onPick,
  });

  final FinanceMonth month;
  final CategoryColors colors;
  final String selectedId;
  final ValueChanged<Category> onPick;

  /// The owner's order: what they log most comes first.
  static const _groups = [
    BudgetGroup.expenses,
    BudgetGroup.bills,
    BudgetGroup.debt,
    BudgetGroup.savings,
    BudgetGroup.income,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ShaderMask(
      // The bottom edge fades so it reads as "more below", not cut off.
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0.88, 1],
        colors: [AppColors.ink, Colors.transparent],
      ).createShader(bounds),
      blendMode: BlendMode.dstIn,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          for (final g in _groups)
            if (month.categories.where((c) => c.group == g).toList()
                case final cats when cats.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                child: Semantics(
                  header: true,
                  child: Text(groupName(g), style: theme.textTheme.labelLarge),
                ),
              ),
              Wrap(
                runSpacing: 4,
                children: [
                  for (final c in cats)
                    _GridTile(
                      category: c,
                      color: colors.of(c),
                      selected: c.id == selectedId,
                      onTap: () => onPick(c),
                    ),
                ],
              ),
            ],
        ],
      ),
    );
  }
}

String groupName(BudgetGroup g) => switch (g) {
  BudgetGroup.income => 'Income',
  BudgetGroup.savings => 'Savings',
  BudgetGroup.bills => 'Bills',
  BudgetGroup.expenses => 'Expenses',
  BudgetGroup.debt => 'Debt',
};

class _GridTile extends StatelessWidget {
  const _GridTile({
    required this.category,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Four to a row; the label wraps, it never shifts the tiles.
    final width = (MediaQuery.sizeOf(context).width - 40) / 4;
    return Semantics(
      button: true,
      selected: selected,
      child: PressScale(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: width,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              child: Column(
                children: [
                  // The ring sits outside the tile so it never shifts.
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(
                        width: 2,
                        color: selected ? AppColors.ink : Colors.transparent,
                      ),
                    ),
                    child: IconTile(
                      color: color,
                      icon: categoryIcon(category.icon),
                      iconColor: AppColors.ink,
                      size: 48,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    category.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.ink,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Digits floating on the ground, no boxes: the amount above stays the
/// loudest thing on the screen.
class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey, required this.onBackspace});

  final ValueChanged<String> onKey;
  final VoidCallback onBackspace;

  static const _keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0'];

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.headlineSmall
        ?.copyWith(fontFamily: AppFonts.sans, fontWeight: FontWeight.w500);
    final keys = [
      for (final k in _keys)
        _Key(
          label: k == '.' ? 'Decimal point' : k,
          onTap: () => onKey(k),
          child: Text(k, style: style),
        ),
      _Key(
        label: 'Delete',
        onTap: onBackspace,
        child: const Icon(Icons.chevron_left, size: 28),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          for (var row = 0; row < 4; row++)
            SizedBox(
              height: 56,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final key in keys.skip(row * 3).take(3))
                    Expanded(child: key),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.onTap, required this.child});

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      // Keys are hit many times an entry: a press scale answers at once,
      // where a spreading ripple would trail behind fast typing.
      child: PressScale(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          splashFactory: NoSplash.splashFactory,
          highlightColor: AppColors.ink.withValues(alpha: 0.08),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.status});

  final ({String text, bool error})? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedSwitcher(
      duration: Motion.fast,
      child: switch (status) {
        (:final text, :final error) => Padding(
          key: ValueKey(text),
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: Semantics(
            liveRegion: true,
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: error ? AppColors.seal : AppColors.teal,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        null => const SizedBox(width: double.infinity),
      },
    );
  }
}

class _SaveButtons extends StatelessWidget {
  const _SaveButtons({required this.saving, required this.onSave});

  final bool saving;
  final ValueChanged<bool>? onSave;

  @override
  Widget build(BuildContext context) {
    final save = onSave;
    final busy = saving || save == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(
            onPressed: busy ? null : () => save(false),
            child: AnimatedSwitcher(
              duration: Motion.fast,
              child: saving
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: NightColors.ground,
                      ),
                    )
                  : const Text('Save'),
            ),
          ),
          TextButton(
            onPressed: busy ? null : () => save(true),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.inkSoft,
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Save and add another'),
          ),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final retry = onRetry;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: retry == null ? AppColors.inkSoft : AppColors.seal,
            ),
          ),
          if (retry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: retry, child: const Text('Try again')),
          ],
        ],
      ),
    );
  }
}

class TextSheet extends StatefulWidget {
  const TextSheet({
    super.key,
    required this.title,
    required this.label,
    required this.initial,
    required this.maxLength,
    required this.capitalization,
  });

  final String title, label, initial;
  final int maxLength;
  final TextCapitalization capitalization;

  @override
  State<TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<TextSheet> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Scrolls: at large text the keyboard leaves less than it needs.
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            inputFormatters: [RuneLimit(widget.maxLength)],
            textCapitalization: widget.capitalization,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _done(),
            decoration: InputDecoration(
              labelText: widget.label,
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _done, child: const Text('Done')),
        ],
      ),
    );
  }
}

/// Caps text at [max] Unicode code points, which is how the database
/// counts. Flutter's own limit counts what the eye sees, so a run of
/// emoji could pass it and still fail the column check.
class RuneLimit extends TextInputFormatter {
  const RuneLimit(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.runes.length <= max) return newValue;
    final text = String.fromCharCodes(newValue.text.runes.take(max));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// The location, then the note, in one sheet. Every change is reported as
/// it happens, so closing the sheet any way keeps the text.
class DetailsSheet extends StatefulWidget {
  const DetailsSheet({
    super.key,
    required this.location,
    required this.note,
    required this.onChanged,
    required this.everyMonth,
    required this.onEveryMonth,
  });

  final String location, note;
  final bool everyMonth;
  final ValueChanged<bool> onEveryMonth;
  final void Function(String location, String note) onChanged;

  @override
  State<DetailsSheet> createState() => _DetailsSheetState();
}

class _DetailsSheetState extends State<DetailsSheet> {
  static const _locationMax = 100, _noteMax = 200;

  /// The counter shows only this close to a limit.
  static const _counterFrom = 20;

  late final _location = TextEditingController(text: widget.location);
  late final _note = TextEditingController(text: widget.note);
  late var _everyMonth = widget.everyMonth;

  @override
  void initState() {
    super.initState();
    _location.addListener(_changed);
    _note.addListener(_changed);
  }

  @override
  void dispose() {
    _location.dispose();
    _note.dispose();
    super.dispose();
  }

  void _changed() {
    widget.onChanged(_location.text, _note.text);
    setState(() {});
  }

  void _done() => Navigator.of(context).pop();

  String _counter(TextEditingController c, int max) {
    final n = c.text.runes.length;
    return n >= max - _counterFrom ? '$n/$max' : '';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Details', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 12),
          TextField(
            controller: _location,
            autofocus: true,
            inputFormatters: const [RuneLimit(_locationMax)],
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Where was it?',
              prefixIcon: const Icon(Icons.place_outlined),
              counterText: _counter(_location, _locationMax),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            // A few lines so a long note can be read back; text keyboard
            // keeps Done as the action instead of a new line.
            minLines: 1,
            maxLines: 3,
            keyboardType: TextInputType.text,
            inputFormatters: const [RuneLimit(_noteMax)],
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _done(),
            decoration: InputDecoration(
              labelText: 'What was it?',
              prefixIcon: const Icon(Icons.edit_outlined),
              counterText: _counter(_note, _noteMax),
            ),
          ),
          EveryMonthRow.sheet(
            on: _everyMonth,
            onChanged: (on) {
              widget.onEveryMonth(on);
              setState(() => _everyMonth = on);
            },
          ),
          const SizedBox(height: 12),
          PressScale(
            child: FilledButton(onPressed: _done, child: const Text('Done')),
          ),
        ],
      ),
    );
  }
}

/// Material's date picker, except its typing mode puts the slashes in:
/// the number pad has no slash key, and Material's field takes no
/// formatter.
class DayDialog extends StatefulWidget {
  const DayDialog({
    super.key,
    required this.initial,
    required this.first,
    required this.last,
  });

  final DateTime initial, first, last;

  @override
  State<DayDialog> createState() => _DayDialogState();
}

class _DayDialogState extends State<DayDialog> {
  late var _day = widget.initial;
  var _typing = false;
  String? _error;
  late final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  bool _inRange(DateTime d) =>
      !d.isBefore(widget.first) && !d.isAfter(widget.last);

  void _toggle() => setState(() {
    _typing = !_typing;
    _error = null;
    if (_typing) _field.text = formatTypedDate(_day);
  });

  void _typed(String text) {
    final d = parseTypedDate(text);
    setState(() {
      _error = null;
      if (d != null && _inRange(d)) _day = d;
    });
  }

  void _ok() {
    if (!_typing) return Navigator.of(context).pop(_day);
    final d = parseTypedDate(_field.text);
    final error = d == null
        ? 'Enter a date like ${formatTypedDate(widget.last)}.'
        : !_inRange(d)
        ? 'Pick a day from ${formatTypedDate(widget.first)} to today.'
        : null;
    if (error != null) return setState(() => _error = error);
    Navigator.of(context).pop(d);
  }

  // Material's own portrait sizes, so this looks just like its picker.
  static const _calendarSize = Size(360, 568);
  static const _typingSize = Size(328, 270);

  @override
  Widget build(BuildContext context) {
    final picker = DatePickerTheme.of(context);
    final defaults = DatePickerTheme.defaults(context);
    final strings = MaterialLocalizations.of(context);
    final headerInk =
        picker.headerForegroundColor ?? defaults.headerForegroundColor;
    // Material grows the dialog with the text size, up to 3x.
    final scale =
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 3).scale(14) /
        14;
    final size = (_typing ? _typingSize : _calendarSize) * scale;

    final header = SizedBox(
      height: 120 * (scale > 1.3 ? scale - 0.2 : 1),
      child: Material(
        color: picker.headerBackgroundColor ?? defaults.headerBackgroundColor,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: 24,
            end: 12,
            bottom: 12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              // Empty, as before: no "Select date" caption.
              Text(
                '',
                style: (picker.headerHelpStyle ?? defaults.headerHelpStyle)
                    ?.copyWith(color: headerInk),
              ),
              const Flexible(child: SizedBox(height: 38)),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.formatMediumDate(_day),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          (picker.headerHeadlineStyle ??
                                  defaults.headerHeadlineStyle)
                              ?.copyWith(color: headerInk),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      _typing ? Icons.calendar_today : Icons.edit_outlined,
                    ),
                    color: headerInk,
                    tooltip: _typing
                        ? strings.calendarModeButtonLabel
                        : strings.inputDateModeButtonLabel,
                    onPressed: _toggle,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final body = _typing
        ? SizedBox(
            height: 98,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Center(
                child: TextField(
                  controller: _field,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [DateDigitsFormatter()],
                  onChanged: _typed,
                  onSubmitted: (_) => _ok(),
                  decoration: InputDecoration(
                    labelText: strings.dateInputLabel,
                    hintText: strings.dateHelpText,
                    errorText: _error,
                  ),
                ),
              ),
            ),
          )
        : CalendarDatePicker(
            initialDate: _day,
            firstDate: widget.first,
            lastDate: widget.last,
            onDateChanged: (d) => setState(() => _day = d),
          );

    final actions = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: OverflowBar(
            spacing: 8,
            children: [
              TextButton(
                style: picker.cancelButtonStyle ?? defaults.cancelButtonStyle,
                onPressed: () => Navigator.of(context).pop(),
                child: Text(strings.cancelButtonLabel),
              ),
              TextButton(
                style: picker.confirmButtonStyle ?? defaults.confirmButtonStyle,
                onPressed: _ok,
                child: Text(strings.okButtonLabel),
              ),
            ],
          ),
        ),
      ),
    );

    return Dialog(
      backgroundColor: picker.backgroundColor ?? defaults.backgroundColor,
      elevation: picker.elevation ?? defaults.elevation,
      shadowColor: picker.shadowColor ?? defaults.shadowColor,
      surfaceTintColor: picker.surfaceTintColor ?? defaults.surfaceTintColor,
      shape: picker.shape ?? defaults.shape,
      clipBehavior: Clip.antiAlias,
      child: AnimatedContainer(
        width: size.width,
        height: size.height,
        // Material's own resize between the two modes.
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeIn,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 3,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Divider(height: 0, color: picker.dividerColor),
              Expanded(child: body),
              actions,
            ],
          ),
        ),
      ),
    );
  }
}

/// Digits only, with the slashes put in as they're typed: "01012001"
/// reads "01/01/2001". Deleting a slash takes the digit before it, or the
/// slash would just come back.
@visibleForTesting
class DateDigitsFormatter extends TextInputFormatter {
  static final _nonDigit = RegExp(r'\D');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    final cursor = newValue.selection.baseOffset.clamp(0, text.length);
    var before = text.substring(0, cursor).replaceAll(_nonDigit, '');
    final after = text.substring(cursor).replaceAll(_nonDigit, '');
    final old = oldValue.text;
    final deletedSlash =
        old.length == text.length + 1 &&
        old[cursor] == '/' &&
        old.replaceRange(cursor, cursor + 1, '') == text;
    if (deletedSlash && before.isNotEmpty) {
      before = before.substring(0, before.length - 1);
    }
    final digits = before + after;
    final kept = digits.length > 8 ? digits.substring(0, 8) : digits;
    final formatted = _slashed(kept);
    final at = _slashed(before.length > 8 ? before.substring(0, 8) : before);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: at.length),
    );
  }

  static String _slashed(String digits) {
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2 || i == 4) out.write('/');
      out.write(digits[i]);
    }
    return out.toString();
  }
}

/// "01/31/2026" for Jan 31; null unless it's a whole, real date.
@visibleForTesting
DateTime? parseTypedDate(String text) {
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(text);
  if (m == null) return null;
  final [month, day, year] = [
    for (final g in [1, 2, 3]) int.parse(m.group(g)!),
  ];
  final date = DateTime(year, month, day);
  // DateTime rolls Feb 30 into March; a typo shouldn't.
  return date.month == month && date.day == day ? date : null;
}

@visibleForTesting
String formatTypedDate(DateTime d) =>
    '${d.month.toString().padLeft(2, '0')}/'
    '${d.day.toString().padLeft(2, '0')}/${d.year}';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String dayLabel(DateTime date, DateTime today) {
  final day = DateTime(date.year, date.month, date.day);
  final short = '${_weekdays[day.weekday - 1]} ${day.day}';
  final t = DateTime(today.year, today.month, today.day);
  if (day == t) return 'Today, $short';
  if (day == DateTime(t.year, t.month, t.day - 1)) return 'Yesterday, $short';
  final month = _months[day.month - 1];
  return day.year == t.year ? '$short $month' : '$short $month ${day.year}';
}
