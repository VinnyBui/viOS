import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/cobalt.dart';
import '../../../core/widgets/press_scale.dart';
import '../data/finance_providers.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import 'add_transaction_screen.dart';
import 'amount_input.dart';
import 'category_style.dart';

/// One logged entry, to fix or delete. Every change saves as it's made;
/// one that fails goes back to what was saved and says so.
///
/// The trash pops with the entry as last saved, and Home deletes it, so
/// both ways of deleting share one Undo.
class EntryScreen extends ConsumerStatefulWidget {
  const EntryScreen({super.key, required this.transaction});

  final Transaction transaction;

  @override
  ConsumerState<EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends ConsumerState<EntryScreen> {
  /// What the server has.
  late var _saved = widget.transaction;

  /// What the screen shows: ahead of [_saved] while a save is on its way.
  late var _entry = widget.transaction;

  String? _error;

  late final _amount = TextEditingController(
    text: GroupThousands.group(moneyInput(_entry.amountCents)),
  );

  // Rebuilds on focus so the pencil can hide while the amount is edited.
  late final _amountCursor = EndCursor(_amount, onFocusChange: _amountFocused);

  FocusNode get _amountFocus => _amountCursor.focus;

  @override
  void dispose() {
    _amount.dispose();
    _amountCursor.dispose();
    super.dispose();
  }

  DateTime get _today {
    final t = ref.read(todayProvider);
    return DateTime(t.year, t.month, t.day);
  }

  void _amountFocused() {
    if (!mounted) return;
    if (!_amountFocus.hasFocus) _commitAmount();
    setState(() {});
  }

  /// An empty or unreadable amount goes back to the saved one rather than
  /// saving nothing.
  void _commitAmount() {
    final cents = parseMoney(_amount.text);
    if (cents == null || cents == 0) {
      _amount.text = GroupThousands.group(moneyInput(_entry.amountCents));
      setState(() => _error = r'Enter an amount like 18.40, up to $99,999.99.');
      return;
    }
    _save(_entry.copyWith(amountCents: cents));
  }

  Future<void> _save(Transaction next) async {
    final before = _saved;
    if (_same(next, _entry)) return;
    setState(() {
      _entry = next;
      _error = null;
    });
    // Read up front: a save started on the way out finishes after dispose.
    final repository = ref.read(financeRepositoryProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await repository.updateTransaction(next);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _entry = _saved;
        _amount.text = GroupThousands.group(moneyInput(_saved.amountCents));
        _error = e is FinanceFailure
            ? e.message
            : "Couldn't save the change. Try again.";
      });
      return;
    }
    _saved = next;
    // Moving an entry to another month changes both months.
    for (final d in {_monthOf(before.date), _monthOf(next.date)}) {
      container.invalidate(financeMonthProvider(d));
    }
  }

  static DateTime _monthOf(DateTime d) => DateTime(d.year, d.month);

  static bool _same(Transaction a, Transaction b) =>
      a.categoryId == b.categoryId &&
      a.amountCents == b.amountCents &&
      a.date == b.date &&
      a.note == b.note &&
      (a.location ?? '') == (b.location ?? '');

  Future<void> _pickDay() async {
    final today = _today;
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => DayDialog(
        initial: _entry.date,
        first: DateTime(today.year - 2, today.month, today.day),
        last: today,
      ),
    );
    if (picked != null) _save(_entry.copyWith(date: picked));
  }

  Future<void> _editText({
    required String title,
    required String label,
    required String initial,
    required int maxLength,
    required TextCapitalization capitalization,
    required Transaction Function(String text) apply,
  }) async {
    final text = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => TextSheet(
        title: title,
        label: label,
        initial: initial,
        maxLength: maxLength,
        capitalization: capitalization,
      ),
    );
    if (text != null) _save(apply(text.trim()));
  }

  Future<void> _pickCategory(FinanceMonth month) async {
    final picked = await showModalBottomSheet<Category>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: CategoryGrid(
          month: month,
          colors: CategoryColors(month.categories),
          selectedId: _entry.categoryId,
          onPick: (c) => Navigator.of(context).pop(c),
        ),
      ),
    );
    if (picked != null) _save(_entry.copyWith(categoryId: picked.id));
  }

  void _delete() {
    _amountFocus.unfocus();
    Navigator.of(context).pop(_saved);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = ref.watch(todayProvider);
    final month = ref.watch(financeMonthProvider(_monthOf(_saved.date))).value;
    final category = month?.category(_entry.categoryId);
    final location = _entry.location?.trim() ?? '';

    final Widget errorLine = switch (_error) {
      final error? => Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: Semantics(
          liveRegion: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline, size: 18, color: AppColors.seal),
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
        ),
      ),
      null => const SizedBox(width: double.infinity),
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        // Leaving while typing still saves what was typed.
        onPopInvokedWithResult: (didPop, result) {
          if (didPop && result == null && _amountFocus.hasFocus) {
            _commitAmount();
          }
        },
        child: Scaffold(
          body: Stack(
            children: [
              const Positioned(top: 0, left: 0, right: 0, child: CobaltField()),
              SafeArea(
                child: GestureDetector(
                  // Tapping off the amount finishes editing it.
                  behavior: HitTestBehavior.translucent,
                  onTap: _amountFocus.unfocus,
                  child: SingleChildScrollView(
                    // The scaffold already lifts the page above the keyboard.
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: 'Back',
                                color: AppColors.ink,
                                icon: const Icon(Icons.arrow_back),
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Delete entry',
                                color: AppColors.seal,
                                icon: const Icon(Icons.delete_outline),
                                onPressed: _delete,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),
                        Center(
                          child: IconTile(
                            color: category == null
                                ? NightColors.rule
                                : CategoryColors(month!.categories)
                                      .of(category),
                            icon: category == null
                                ? Icons.help_outline
                                : categoryIcon(category.icon),
                            iconColor: AppColors.ink,
                            size: 56,
                            radius: 14,
                          ),
                        ),
                        // Only the location: the category is right below.
                        if (location.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                            child: Text(
                              location,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: _AmountField(
                            controller: _amount,
                            cursor: _amountCursor,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: _CategoryPill(
                            category: category,
                            color: category == null
                                ? NightColors.rule
                                : CategoryColors(month!.categories)
                                      .of(category),
                            onTap: month == null
                                ? null
                                : () => _pickCategory(month),
                          ),
                        ),
                        const SizedBox(height: 32),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: _DetailsCard(
                            rows: [
                              _DetailRow(
                                icon: Icons.calendar_today_outlined,
                                label: 'Date',
                                value: dayLabel(_entry.date, today),
                                onTap: _pickDay,
                              ),
                              _DetailRow(
                                icon: Icons.place_outlined,
                                label: 'Location',
                                value: location,
                                empty: 'Add a location',
                                onTap: () => _editText(
                                  title: 'Location',
                                  label: 'Where was it?',
                                  initial: location,
                                  maxLength: 100,
                                  capitalization: TextCapitalization.words,
                                  apply: (text) => _entry.copyWith(
                                    location: () => text.isEmpty ? null : text,
                                  ),
                                ),
                              ),
                              _DetailRow(
                                icon: Icons.edit_outlined,
                                label: 'Note',
                                value: _entry.note,
                                empty: 'Add a note',
                                onTap: () => _editText(
                                  title: 'Note',
                                  label: 'What was it?',
                                  initial: _entry.note,
                                  maxLength: 200,
                                  capitalization: TextCapitalization.sentences,
                                  apply: (text) => _entry.copyWith(note: text),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // The error line opens smoothly; under reduced
                        // motion it just appears.
                        if (Motion.reduced(context))
                          errorLine
                        else
                          AnimatedSize(
                            duration: Motion.fast,
                            curve: Motion.easeOut,
                            alignment: Alignment.topCenter,
                            child: errorLine,
                          ),
                        if (_saved.wallet case final wallet?)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.account_balance_wallet_outlined,
                                  size: 13,
                                  color: AppColors.inkSoft,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Added from ${wallet.label}',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppColors.inkSoft,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                          child: Text(
                            'Changes save as you make them',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The amount, big and centred, with a pencil to its right that puts the
/// cursor in it. The pencil never pushes the amount off centre.
class _AmountField extends StatelessWidget {
  const _AmountField({required this.controller, required this.cursor});

  final TextEditingController controller;
  final EndCursor cursor;

  static const _pencil = 48.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          // Never cut an amount short: the type shrinks until the whole of
          // it fits between the pencil and its mirror.
          final room = constraints.maxWidth - _pencil * 2;
          // The field is a little wider than its text: the cursor.
          final fit = room - 8;
          final full = theme.textTheme.displayLarge!.copyWith(
            color: AppColors.ink,
          );
          final width = (TextPainter(
            text: TextSpan(
              text: '\$${controller.text.isEmpty ? '0' : controller.text}',
              style: full,
            ),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout()).width;
          final style = width <= fit
              ? full
              : full.copyWith(fontSize: full.fontSize! * fit / width);
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(width: _pencil),
              // Outside the field so it shows even while the field is empty.
              Text(r'$', style: style),
              ConstrainedBox(
                constraints: BoxConstraints(minWidth: 32, maxWidth: room),
                child: IntrinsicWidth(
                  // The field shows only digits, so screen readers get its
                  // name.
                  child: Semantics(
                    label: 'Amount in dollars',
                    child: TextField(
                      key: const ValueKey('amount'),
                      controller: controller,
                      focusNode: cursor.focus,
                      onTap: cursor.onTap,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        const GroupThousands(),
                      ],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => cursor.focus.unfocus(),
                      textAlign: TextAlign.center,
                      style: style,
                      decoration: InputDecoration(
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: '0',
                        hintStyle: style.copyWith(color: AppColors.inkMuted),
                      ),
                    ),
                  ),
                ),
              ),
              // Only an invitation to edit: gone while the amount is being
              // edited, its space kept so the amount doesn't move.
              SizedBox(
                width: _pencil,
                child: cursor.focus.hasFocus
                    ? null
                    : IconButton(
                        tooltip: 'Edit amount',
                        color: AppColors.ink,
                        onPressed: cursor.focus.requestFocus,
                        icon: const Icon(Icons.edit_outlined),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The category as a pill: its colour, its icon and its name. Tapping it
/// opens every category to move the entry to.
class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.category,
    required this.color,
    required this.onTap,
  });

  final Category? category;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = category;
    final name = c?.name ?? 'No category';
    return Semantics(
      button: true,
      label: 'Category, $name. Change',
      excludeSemantics: true,
      child: PressScale(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9999),
          // A 48dp target around a 40dp pill.
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
              decoration: BoxDecoration(
                color: NightColors.rule,
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconTile(
                    color: color,
                    icon: c == null ? Icons.help_outline : categoryIcon(c.icon),
                    iconColor: AppColors.ink,
                    size: 28,
                    radius: 9999,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      name,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.expand_more, size: 18, color: AppColors.ink),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The date, location and note as hairline-ruled rows on one card.
class _DetailsCard extends StatelessWidget {
  const _DetailsCard({required this.rows});

  final List<_DetailRow> rows;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NightColors.card,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, color: NightColors.rule),
            row,
          ],
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.empty = '',
  });

  final IconData icon;
  final String label, value;

  /// Shown, quieter, when there's no [value] yet.
  final String empty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missing = value.isEmpty;
    return Semantics(
      button: true,
      label: missing ? '$label, none. $empty' : '$label, $value. Change',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final labelStyle = theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.inkSoft,
                );
                final valueText = Text(
                  missing ? empty : value,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: missing ? AppColors.inkMuted : AppColors.ink,
                    fontWeight: missing ? FontWeight.w500 : FontWeight.w600,
                  ),
                );
                // At large text the label would squeeze the value to a
                // letter a line, so the value moves under it instead.
                final labelWidth = (TextPainter(
                  text: TextSpan(text: label, style: labelStyle),
                  textDirection: TextDirection.ltr,
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout()).width;
                final stacked = labelWidth > constraints.maxWidth * 0.4;
                final labelText = Text(label, style: labelStyle);
                return Row(
                  children: [
                    Icon(icon, size: 20, color: AppColors.inkSoft),
                    const SizedBox(width: 12),
                    if (stacked)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [labelText, valueText],
                        ),
                      )
                    else ...[
                      labelText,
                      const SizedBox(width: 16),
                      // Long values wrap on the right rather than being cut.
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: DefaultTextStyle.merge(
                            textAlign: TextAlign.end,
                            child: valueText,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: AppColors.inkSoft,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
