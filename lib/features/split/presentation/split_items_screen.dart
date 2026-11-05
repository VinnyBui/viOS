import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/press_in.dart';
import '../../../core/widgets/skeleton.dart';
import '../../finance/domain/money.dart';
import '../../finance/presentation/amount_input.dart';
import '../domain/split_draft.dart';
import '../domain/split_math.dart';
import 'split_controller.dart';
import 'split_widgets.dart';

/// The bill's items, tax and tip: checked after a scan, or typed in.
class SplitItemsScreen extends ConsumerWidget {
  const SplitItemsScreen({super.key});

  Future<void> _editPlace(BuildContext context, WidgetRef ref) async {
    final place = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _PlaceSheet(place: ref.read(splitProvider).place),
    );
    if (place != null) ref.read(splitProvider.notifier).setPlace(place);
  }

  Future<void> _editItem(BuildContext context, WidgetRef ref, int? at) async {
    final items = ref.read(splitProvider).items;
    final result = await showModalBottomSheet<_ItemResult>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ItemSheet(item: at == null ? null : items[at]),
    );
    if (result == null) return;
    final split = ref.read(splitProvider.notifier);
    switch ((result, at)) {
      case (_Removed(), final i?):
        split.removeItem(i);
      case (_Saved(:final name, :final cents), final i?):
        split.updateItem(i, name, cents);
      case (_Saved(:final name, :final cents), null):
        split.addItem(name, cents);
      case (_Removed(), null):
        break;
    }
  }

  /// Removes it at once and offers Undo, as a deleted transaction does.
  void _remove(BuildContext context, WidgetRef ref, int at) {
    final split = ref.read(splitProvider.notifier);
    final item = ref.read(splitProvider).items[at];
    split.removeItem(at);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Removed ${item.name} · ${formatMoney(item.cents)}'),
          duration: Motion.undo,
          // Screen reader users get as long as they need to reach Undo.
          persist: MediaQuery.accessibleNavigationOf(context),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => split.restoreItem(at, item),
          ),
        ),
      );
  }

  Future<void> _editTax(BuildContext context, WidgetRef ref) async {
    final cents = await showAmountSheet(
      context,
      title: 'Tax',
      initialCents: ref.read(splitProvider).taxCents,
    );
    if (cents != null) ref.read(splitProvider.notifier).setTax(cents);
  }

  Future<void> _editDiscount(BuildContext context, WidgetRef ref) async {
    final draft = ref.read(splitProvider);
    final discount = await showModalBottomSheet<Discount>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _DiscountSheet(
        discount: draft.discount,
        subtotalCents: draft.subtotalCents,
      ),
    );
    if (discount == null) return;
    ref.read(splitProvider.notifier).setDiscount(discount);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(splitProvider);
    final split = ref.read(splitProvider.notifier);
    final theme = Theme.of(context);
    final items = draft.items;
    final reading = draft.scan is Reading;
    final failed = switch (draft.scan) {
      ScanFailed(:final message) => message,
      _ => null,
    };
    final scanned = draft.scan is Read;
    final place = draft.place.trim();
    void evenly() {
      split.useEvenly();
      context.push(Routes.splitEven);
    }

    // Still reading: watch it happen, or give up and type.
    if (reading) {
      return SplitPage(
        header: const _ReadingHeader(),
        content: const [SizedBox(height: 16), _ReadingRows()],
        footer: SplitFooter(
          ruled: false,
          children: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: split.stopScan,
              child: const Text('Type it in instead'),
            ),
          ],
        ),
      );
    }

    // Nothing yet and nothing coming: the first item is typed right here.
    if (items.isEmpty) {
      return SplitPage(
        title: 'What did you order?',
        subtitle: 'Add each item from the receipt. Tax and tip come after.',
        content: [
          _FirstItem(error: failed, onAdd: split.addItem, onEvenly: evenly),
        ],
      );
    }

    return SplitPage(
      header: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PlaceTitle(place: place, onTap: () => _editPlace(context, ref)),
            const SizedBox(height: 4),
            Padding(
              padding: EdgeInsets.zero,
              child: Text(
                switch (draft.scan) {
                  Read(:final receipt) when receipt.discountCents > 0 =>
                    '${_count(items.length, 'item')} read, with '
                        '${formatMoney(receipt.discountCents)} in discounts '
                        'taken off. Tap one to fix it.',
                  Read() =>
                    '${_count(items.length, 'item')} read. Tap one to fix it.',
                  _ => '${_count(items.length, 'item')}. Tap one to change it.',
                },
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: NightColors.note,
                ),
              ),
            ),
          ],
        ),
      ),
      content: [
        const SizedBox(height: 8),
        ...[
          // Read items arrive one after another; typed ones just appear.
          for (final (i, item) in items.indexed)
            _ArriveIn(
              index: scanned ? i : 0,
              child: _ItemRow(
                // Keyed by the item, so a swiped row's state can't pass to
                // the one that moves up into its place.
                key: ObjectKey(item),
                item: item,
                onTap: () => _editItem(context, ref, i),
                onRemove: () => _remove(context, ref, i),
              ),
            ),
          _AddRow(onTap: () => _editItem(context, ref, null)),
          const SizedBox(height: 20),
          TotalLine(label: 'Subtotal', value: formatMoney(draft.subtotalCents)),
          TotalLine(
            label: 'Discount',
            value: draft.discountCents == 0
                ? 'None'
                : '−${formatMoney(draft.discountCents)}',
            valueColor: draft.discountCents == 0 ? null : AppColors.teal,
            note: _discountNote(draft),
            onTap: () => _editDiscount(context, ref),
          ),
          TotalLine(
            label: 'Tax',
            value: formatMoney(draft.taxCents),
            onTap: () => _editTax(context, ref),
          ),
          TipPicker(
            tip: draft.tip,
            baseCents: draft.tipBaseCents,
            onChanged: split.setTip,
          ),
          const SizedBox(height: 4),
          const Divider(),
          TotalLine(
            label: 'Total',
            value: formatMoney(draft.totalCents),
            strong: true,
          ),
          if (draft.scan case Read(:final receipt))
            if (receipt.totalCents case final printed?)
              _Check(
                expected: printed - (receipt.tipCents ?? 0),
                actual: draft.beforeTipCents,
              ),
        ],
      ],
      footer: SplitFooter(
        children: [
          FilledButton(
            onPressed: () => context.push(Routes.splitAssign),
            child: const Text('Next: who had what'),
          ),
          const SizedBox(height: 4),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: evenly,
            child: const Text('Split evenly'),
          ),
        ],
      ),
    );
  }
}

String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

/// "10% off", and "From the receipt" while it's still what the scan read.
String? _discountNote(SplitDraft draft) {
  final scanned = switch (draft.scan) {
    Read(:final receipt) when receipt.billDiscountCents > 0 =>
      draft.discount == DiscountAmount(receipt.billDiscountCents),
    _ => false,
  };
  final parts = [
    if (draft.discount case DiscountPercent(:final percent)) '$percent% off',
    if (scanned) 'From the receipt',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// The place as the title, with a pencil that hides while it's changed.
class _PlaceTitle extends StatefulWidget {
  const _PlaceTitle({required this.place, required this.onTap});

  final String place;
  final Future<void> Function() onTap;

  @override
  State<_PlaceTitle> createState() => _PlaceTitleState();
}

class _PlaceTitleState extends State<_PlaceTitle> {
  var _editing = false;

  Future<void> _tap() async {
    setState(() => _editing = true);
    try {
      await widget.onTap();
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    return Semantics(
      button: true,
      header: true,
      label: place.isEmpty ? 'Add a place' : '$place. Change',
      excludeSemantics: true,
      child: InkWell(
        onTap: _editing ? null : _tap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  place.isEmpty ? 'Add a place' : place,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: place.isEmpty ? AppColors.inkMuted : null,
                  ),
                ),
              ),
              Pencil(
                hidden: _editing,
                size: 20,
                padding: const EdgeInsets.only(left: 8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tap to change it; swipe left to remove it, like a transaction. Screen
/// readers get Remove as an action, since they can't swipe.
class _ItemRow extends StatefulWidget {
  const _ItemRow({
    super.key,
    required this.item,
    required this.onTap,
    required this.onRemove,
  });

  final SplitItem item;
  final VoidCallback onTap, onRemove;

  @override
  State<_ItemRow> createState() => _ItemRowState();
}

class _ItemRowState extends State<_ItemRow> {
  // Clear at rest so the glow shows through; filled once it moves, so the
  // delete tile only shows beside the row, not through it.
  bool _moving = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Dismissible(
      key: ObjectKey(item),
      direction: DismissDirection.endToStart,
      onUpdate: (details) {
        if (details.reached && !details.previousReached) {
          HapticFeedback.mediumImpact();
        }
        final moving = details.progress > 0;
        if (moving != _moving) setState(() => _moving = moving);
      },
      onDismissed: (_) => widget.onRemove(),
      background: const DeleteTile(),
      child: Semantics(
        button: true,
        label: '${item.name}, ${formatMoney(item.cents)}',
        onTapHint: 'Change',
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Remove'): widget.onRemove,
        },
        excludeSemantics: true,
        child: Material(
          color: _moving ? NightColors.ground : Colors.transparent,
          child: PressIn(
            onTap: widget.onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: NightColors.rule)),
              ),
              child: NameAndAmount(
                name: item.name,
                amount: formatMoney(item.cents),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddRow extends StatelessWidget {
  const _AddRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            const Icon(Icons.add, size: 20, color: AppColors.ink),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                'Add another item',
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

/// Whether items and tax match what the receipt printed.
class _Check extends StatelessWidget {
  const _Check({required this.expected, required this.actual});

  final int expected, actual;

  @override
  Widget build(BuildContext context) {
    final ok = expected == actual;
    final color = ok ? AppColors.teal : AppColors.seal;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ok ? Icons.check : Icons.error_outline, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              ok
                  ? "Matches the receipt's total of ${formatMoney(expected)}."
                  : 'Receipt says ${formatMoney(expected)}, this comes to '
                        '${formatMoney(actual)}. Check for a missed or '
                        'misread item.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Where the items will land while the receipt is read.
class _ReadingRows extends StatelessWidget {
  const _ReadingRows();

  static const _widths = [
    (132.0, 52.0),
    (176.0, 56.0),
    (104.0, 48.0),
    (152.0, 56.0),
    (120.0, 44.0),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: 'Reading the receipt',
      excludeSemantics: true,
      child: Column(
        children: [
          for (final (name, price) in _widths)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: NightColors.rule)),
              ),
              child: Row(
                children: [
                  SkeletonText(style: text.bodyLarge, width: name),
                  const Spacer(),
                  SkeletonText(style: text.titleMedium, width: price),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The first item and its price, typed straight onto the screen. The
/// place goes in on the next screen.
class _FirstItem extends StatefulWidget {
  const _FirstItem({
    required this.error,
    required this.onAdd,
    required this.onEvenly,
  });

  /// Why the scan didn't fill this in, if it tried.
  final String? error;
  final void Function(String name, int cents) onAdd;
  final VoidCallback onEvenly;

  @override
  State<_FirstItem> createState() => _FirstItemState();
}

class _FirstItemState extends State<_FirstItem> {
  final _name = TextEditingController();
  final _price = TextEditingController();
  late final _priceCursor = EndCursor(_price);
  String? _nameError, _priceError;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _priceCursor.dispose();
    super.dispose();
  }

  void _add() {
    final (name, cents, nameError, priceError) = _readItem(_name, _price);
    setState(() {
      _nameError = nameError;
      _priceError = priceError;
    });
    if (name == null || cents == null) return;
    widget.onAdd(name, cents);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = widget.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        if (error != null) ...[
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
          const SizedBox(height: 20),
        ],
        _ItemFields(
          name: _name,
          price: _price,
          priceCursor: _priceCursor,
          nameError: _nameError,
          priceError: _priceError,
          autofocus: true,
          onSubmitted: _add,
        ),
        const SizedBox(height: 8),
        Text(
          'Two of the same? Type it once with the price for both, like '
          '"Iced tea ×2".',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: _add, child: const Text('Add item')),
        const SizedBox(height: 4),
        // In the page, not a pinned footer: over the keyboard a footer
        // would cut off Add item.
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: widget.onEvenly,
          child: const Text('Split evenly'),
        ),
      ],
    );
  }
}

/// The name, and the price beside it (under it at large text).
class _ItemFields extends StatelessWidget {
  const _ItemFields({
    required this.name,
    required this.price,
    required this.priceCursor,
    required this.nameError,
    required this.priceError,
    required this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController name, price;
  final EndCursor priceCursor;
  final String? nameError, priceError;
  final VoidCallback onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final nameField = TextField(
      controller: name,
      autofocus: autofocus,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.next,
      maxLength: 80,
      decoration: InputDecoration(
        labelText: 'Item',
        hintText: 'Cheeseburger',
        counterText: '',
        errorText: nameError,
      ),
      onSubmitted: (_) => priceCursor.focus.requestFocus(),
    );
    final priceField = AmountField(
      controller: price,
      cursor: priceCursor,
      label: 'Price',
      error: priceError,
      onSubmitted: onSubmitted,
    );
    // Side by side while the price fits; stacked at large text.
    final wide = MediaQuery.textScalerOf(context).scale(16) <= 20;
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [nameField, const SizedBox(height: 8), priceField],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: nameField),
        const SizedBox(width: 8),
        SizedBox(width: 136, child: priceField),
      ],
    );
  }
}

/// Reads an item's two fields: the name and cents, or what's wrong.
(String?, int?, String?, String?) _readItem(
  TextEditingController name,
  TextEditingController price,
) {
  final n = name.text.trim();
  final text = price.text.trim();
  final cents = text.isEmpty ? null : parseMoney(text);
  return (
    n.isEmpty ? null : n,
    cents == null || cents == 0 ? null : cents,
    n.isEmpty ? 'Give it a name, like Fries.' : null,
    cents == null || cents == 0
        ? 'Enter a price like 12.50, up to \$99,999.99.'
        : null,
  );
}

sealed class _ItemResult {
  const _ItemResult();
}

final class _Saved extends _ItemResult {
  const _Saved(this.name, this.cents);
  final String name;
  final int cents;
}

final class _Removed extends _ItemResult {
  const _Removed();
}

/// Adds an item, or changes or removes one.
class _ItemSheet extends StatefulWidget {
  const _ItemSheet({this.item});

  final SplitItem? item;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late final _price = TextEditingController(
    text: switch (widget.item) {
      final i? => GroupThousands.group(moneyInput(i.cents)),
      null => '',
    },
  );
  late final _priceCursor = EndCursor(_price);
  String? _nameError, _priceError;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _priceCursor.dispose();
    super.dispose();
  }

  void _save() {
    final (name, cents, nameError, priceError) = _readItem(_name, _price);
    setState(() {
      _nameError = nameError;
      _priceError = priceError;
    });
    if (name == null || cents == null) return;
    Navigator.of(context).pop(_Saved(name, cents));
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.item != null;
    return SheetFields(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  editing ? 'Change item' : 'Add an item',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                _ItemFields(
                  name: _name,
                  price: _price,
                  priceCursor: _priceCursor,
                  nameError: _nameError,
                  priceError: _priceError,
                  autofocus: !editing,
                  onSubmitted: _save,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _save,
                  child: Text(editing ? 'Save' : 'Add item'),
                ),
                if (editing) ...[
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).pop(const _Removed()),
                    child: const Text('Remove item'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The bill's discount, in dollars or as a percent of the items. Pops the
/// new discount, or nothing when it's swiped away.
class _DiscountSheet extends StatefulWidget {
  const _DiscountSheet({required this.discount, required this.subtotalCents});

  final Discount discount;
  final int subtotalCents;

  @override
  State<_DiscountSheet> createState() => _DiscountSheetState();
}

class _DiscountSheetState extends State<_DiscountSheet> {
  late var _percent = widget.discount is DiscountPercent;
  late final _amount = TextEditingController(
    text: switch (widget.discount) {
      DiscountAmount(:final cents) when cents > 0 => GroupThousands.group(
        moneyInput(cents),
      ),
      _ => '',
    },
  );
  late final _pct = TextEditingController(
    text: switch (widget.discount) {
      DiscountPercent(:final percent) => '$percent',
      _ => '',
    },
  );
  late final _amountCursor = EndCursor(_amount);
  late final _pctCursor = EndCursor(_pct);
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _pct.dispose();
    _amountCursor.dispose();
    _pctCursor.dispose();
    super.dispose();
  }

  void _switch(bool percent) {
    setState(() {
      _percent = percent;
      _error = null;
    });
    (percent ? _pctCursor : _amountCursor).focus.requestFocus();
  }

  /// What's typed as a discount, or why it can't be one. Blank or zero is
  /// no discount.
  (Discount?, String?) _read() {
    final subtotal = formatMoney(widget.subtotalCents);
    if (_percent) {
      final text = _pct.text.trim();
      if (text.isEmpty) return (const NoDiscount(), null);
      final percent = int.tryParse(text);
      if (percent == null || percent > 100) {
        return (null, 'Enter a percent from 1 to 100.');
      }
      return (
        percent == 0 ? const NoDiscount() : DiscountPercent(percent),
        null,
      );
    }
    final text = _amount.text.trim();
    if (text.isEmpty) return (const NoDiscount(), null);
    final cents = parseMoney(text);
    if (cents == null) return (null, 'Enter an amount like 4.50.');
    if (cents > widget.subtotalCents) {
      return (
        null,
        "That's more than the $subtotal of items. Enter up to $subtotal.",
      );
    }
    return (cents == 0 ? const NoDiscount() : DiscountAmount(cents), null);
  }

  void _done() {
    final (discount, error) = _read();
    setState(() => _error = error);
    if (discount != null) Navigator.of(context).pop(discount);
  }

  /// What the typed discount takes off, as it's typed.
  String _off() => switch (_read()) {
    (DiscountPercent(:final percent), _) =>
      '−${formatMoney(tipAt(widget.subtotalCents, percent))}',
    (DiscountAmount(:final cents), _) => '−${formatMoney(cents)}',
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final field = _percent
        ? TextField(
            key: const ValueKey('percent'),
            controller: _pct,
            focusNode: _pctCursor.focus,
            onTap: _pctCursor.onTap,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            decoration: InputDecoration(
              labelText: 'Percent off',
              suffixText: '%',
              hintText: '10',
              errorText: _error,
            ),
            onSubmitted: (_) => _done(),
          )
        : AmountField(
            key: const ValueKey('amount'),
            controller: _amount,
            cursor: _amountCursor,
            label: 'Amount off',
            autofocus: true,
            error: _error,
            onSubmitted: _done,
          );
    return SheetFields(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Discount', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 16),
                _AmountOrPercent(percent: _percent, onChanged: _switch),
                const SizedBox(height: 16),
                field,
                const SizedBox(height: 8),
                ListenableBuilder(
                  listenable: _percent ? _pct : _amount,
                  builder: (context, _) => Text(
                    _off(),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: NightColors.note,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: _done, child: const Text('Done')),
                if (widget.discount is! NoDiscount) ...[
                  const SizedBox(height: 4),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.inkSoft,
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () =>
                        Navigator.of(context).pop(const NoDiscount()),
                    child: const Text('Remove discount'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dollars or percent, as two halves of one pill sunk into the sheet.
class _AmountOrPercent extends StatelessWidget {
  const _AmountOrPercent({required this.percent, required this.onChanged});

  final bool percent;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge
        ?.copyWith(fontWeight: FontWeight.w600);
    Widget half(bool value, String label) {
      final on = percent == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          inMutuallyExclusiveGroup: true,
          child: Material(
            color: on ? NightColors.rule : Colors.transparent,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () {
                if (on) return;
                HapticFeedback.selectionClick();
                onChanged(value);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: style?.copyWith(
                      color: on ? Colors.white : AppColors.inkSoft,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: const ShapeDecoration(
        color: NightColors.ground,
        shape: StadiumBorder(),
      ),
      child: Row(
        children: [
          half(false, r'$ Amount'),
          const SizedBox(width: 4),
          half(true, '% Percent'),
        ],
      ),
    );
  }
}

class _PlaceSheet extends StatefulWidget {
  const _PlaceSheet({required this.place});

  final String place;

  @override
  State<_PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<_PlaceSheet> {
  late final _place = TextEditingController(text: widget.place);

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_place.text.trim());

  @override
  Widget build(BuildContext context) {
    return SheetFields(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Place', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 16),
              TextField(
                controller: _place,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Place',
                  hintText: 'Location',
                  counterText: '',
                ),
                onSubmitted: (_) => _done(),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _done, child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
  }
}

/// While the receipt is read: a small receipt with a line moving over it,
/// and how long it's been, so the wait visibly does something. Reduced
/// motion keeps the line still.
class _ReadingHeader extends StatefulWidget {
  const _ReadingHeader();

  @override
  State<_ReadingHeader> createState() => _ReadingHeaderState();
}

class _ReadingHeaderState extends State<_ReadingHeader>
    with SingleTickerProviderStateMixin {
  late final _line = AnimationController(vsync: this, duration: Motion.scanLine)
    ..repeat(reverse: true);
  late final Timer _tick;
  var _seconds = 0;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
  }

  @override
  void dispose() {
    _line.dispose();
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduced = Motion.reduced(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: _Paper(
                  line: reduced ? const AlwaysStoppedAnimation(0.4) : _line,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Reading your receipt',
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Counts only past the first moments, when a wait
                    // starts to need an explanation.
                    Text(
                      _seconds < 2
                          ? 'Reading the receipt…'
                          : 'Reading the receipt… ${_seconds}s',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: NightColors.note,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _seconds < 15
                ? "Usually under 10 seconds. The items land here when it's done."
                : 'Taking longer than usual. Keep waiting, or type it in.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// A receipt drawn small: ink paper, lines of print, and the reading line.
class _Paper extends StatelessWidget {
  const _Paper({required this.line});

  final Animation<double> line;

  static const _lines = [0.5, 0.9, 0.76, 0.84, 0.62, 0.88, 0.7, 0.55];
  static const _width = 88.0, _height = 120.0, _band = 26.0;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: _width,
        height: _height,
        color: AppColors.ink,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(9, 10, 9, 10),
              child: Column(
                children: [
                  for (final w in _lines)
                    Container(
                      width: (_width - 18) * w,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 5),
                      decoration: BoxDecoration(
                        color: AppColors.inkMuted.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
            AnimatedBuilder(
              animation: line,
              builder: (context, child) => Positioned(
                left: 0,
                right: 0,
                top:
                    -_band +
                    (_height + _band) * Motion.easeInOut.transform(line.value),
                height: _band,
                child: child!,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      NightColors.violet.withValues(alpha: 0),
                      NightColors.violet.withValues(alpha: 0.55),
                      NightColors.violet,
                    ],
                    stops: const [0, 0.8, 1],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fades a row in once, a little after the one above it. Reduced motion
/// keeps the fade and drops the rise.
class _ArriveIn extends StatefulWidget {
  const _ArriveIn({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_ArriveIn> createState() => _ArriveInState();
}

class _ArriveInState extends State<_ArriveIn>
    with SingleTickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: Motion.fast);
  late final _curved = CurvedAnimation(parent: _in, curve: Motion.easeOut);
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    // Past eight rows the rest come in together, so a long receipt
    // doesn't keep you waiting a second time.
    _wait = Timer(Motion.stagger * widget.index.clamp(0, 8), _in.forward);
  }

  @override
  void dispose() {
    _wait?.cancel();
    _curved.dispose();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curved,
      child: Motion.reduced(context)
          ? widget.child
          : SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.15),
                end: Offset.zero,
              ).animate(_curved),
              child: widget.child,
            ),
    );
  }
}
