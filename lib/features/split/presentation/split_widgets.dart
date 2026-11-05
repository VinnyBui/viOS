import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/glow_backdrop.dart';
import '../../finance/domain/money.dart';
import '../../finance/presentation/amount_input.dart';
import '../domain/split_draft.dart';
import '../domain/split_math.dart';

/// A step of the split: back, a serif title with one plain line under it,
/// the content, and the step's action pinned to the bottom. The title
/// scrolls with the content, so a small screen at large text still fits.
class SplitPage extends StatelessWidget {
  const SplitPage({
    super.key,
    this.title,
    this.subtitle,
    this.status,
    this.action,
    this.header,
    required this.content,
    this.footer,
    this.padding = const EdgeInsets.fromLTRB(24, 0, 24, 24),
  });

  final String? title, subtitle;

  /// A short live line across from back, like "Reading the receipt…".
  final String? status;

  /// A menu across from back, for what's rarely needed.
  final Widget? action;

  /// Replaces the title block, for screens that lead with a number.
  final Widget? header;
  final List<Widget> content;
  final Widget? footer;

  /// Around the content. The title keeps the 24px margin regardless.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = this.title, subtitle = this.subtitle, status = this.status;
    final inset = EdgeInsets.only(
      left: (24 - padding.left).clamp(0, 24),
      right: (24 - padding.right).clamp(0, 24),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Stack(
          children: [
            const Positioned(top: 0, left: 0, right: 0, child: GlowBackdrop()),
            // Taps' ink paints on the nearest Material; without this one it
            // would be the Scaffold's, under the glow, and half hidden.
            Material(
              type: MaterialType.transparency,
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      // An icon button is inset, so 12 lines its icon up with
                      // the content, as it does for back.
                      padding: EdgeInsets.fromLTRB(
                        12,
                        8,
                        action == null ? 24 : 12,
                        0,
                      ),
                      child: Row(
                        children: [
                          const BackButton(color: AppColors.ink),
                          const SizedBox(width: 8),
                          if (action case final action?) ...[
                            const Spacer(),
                            action,
                          ] else if (status != null)
                            Expanded(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  status,
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: padding,
                        children: [
                          if (header case final header?)
                            Padding(padding: inset, child: header)
                          else if (title != null)
                            Padding(
                              padding: inset.copyWith(top: 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Semantics(
                                    header: true,
                                    child: Text(
                                      title,
                                      style: theme.textTheme.headlineMedium,
                                    ),
                                  ),
                                  if (subtitle != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      subtitle,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(color: NightColors.note),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ...content,
                        ],
                      ),
                    ),
                    ?footer,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The bar along the bottom of a step: a hairline, then whatever sits
/// above the action, then the action.
class SplitFooter extends StatelessWidget {
  const SplitFooter({super.key, required this.children, this.ruled = true});

  final List<Widget> children;
  final bool ruled;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NightColors.ground,
        border: ruled
            ? const Border(top: BorderSide(color: NightColors.rule))
            : null,
      ),
      // At large text on a small phone the footer could crowd out the
      // list, so it never takes more than about half the screen; past
      // that it scrolls.
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.45,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// Each person's colour, so a face reads the same on every screen. The
/// owner is ink; everyone else takes the glow and chart colours in turn,
/// each with whichever label colour stays readable on it.
({Color fill, Color label}) personColors(int person) {
  if (person == 0) return (fill: AppColors.ink, label: NightColors.ground);
  const others = [
    (fill: NightColors.pink, label: NightColors.ground),
    (fill: NightColors.blue, label: Colors.white),
    (fill: ChartColors.bills, label: NightColors.ground),
    (fill: NightColors.deep, label: Colors.white),
  ];
  return others[(person - 1) % others.length];
}

/// A face and a name on a card with a field's underline.
class NameRow extends StatelessWidget {
  const NameRow({
    super.key,
    required this.face,
    required this.child,
    this.editable = true,
    this.trailing,
  });

  final Widget face, child;
  final bool editable;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: trailing == null
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
          : const EdgeInsets.fromLTRB(16, 4, 4, 4),
      decoration: BoxDecoration(
        color: NightColors.card,
        borderRadius: editable
            ? const BorderRadius.vertical(top: Radius.circular(14))
            : BorderRadius.circular(14),
        border: editable
            ? const Border(bottom: BorderSide(color: AppColors.outline))
            : null,
      ),
      child: Row(
        children: [
          face,
          const SizedBox(width: 12),
          Expanded(child: child),
          ?trailing,
        ],
      ),
    );
  }
}

/// A person's initials in their colour. Off, it's a quiet card circle.
class Face extends StatelessWidget {
  const Face({
    super.key,
    required this.person,
    required this.initials,
    this.on = true,
    this.size = 40,
    this.ring = false,
    this.offFill = NightColors.card,
  });

  final int person;
  final String initials;
  final bool on;
  final double size;

  /// Its colour while off; a sheet is already the card colour.
  final Color offFill;

  /// A ground-coloured ring, for faces that overlap in a stack.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final colors = personColors(person);
    final style = Theme.of(context).textTheme.labelMedium;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? colors.fill : offFill,
          shape: BoxShape.circle,
          border: ring ? Border.all(color: NightColors.ground, width: 2) : null,
        ),
        child: FittedBox(
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Text(
              initials,
              style: style?.copyWith(
                fontSize: size < 36 ? 11 : 12,
                fontWeight: FontWeight.w700,
                color: on ? colors.label : AppColors.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A label on the left and an amount on the right. With [onTap], a pencil
/// beside the amount says it can be changed; it hides while it's being
/// changed, as on an entry.
class TotalLine extends StatefulWidget {
  const TotalLine({
    super.key,
    required this.label,
    required this.value,
    this.note,
    this.valueColor,
    this.strong = false,
    this.onTap,
  });

  final String label, value;

  /// A short line under the label, like "10% off".
  final String? note;
  final Color? valueColor;
  final bool strong;

  /// Opens whatever changes it; the pencil comes back when it's done.
  final Future<void> Function()? onTap;

  @override
  State<TotalLine> createState() => _TotalLineState();
}

class _TotalLineState extends State<TotalLine> {
  var _editing = false;

  Future<void> _tap() async {
    setState(() => _editing = true);
    try {
      await widget.onTap!();
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final label = widget.label, value = widget.value, note = widget.note;
    final strong = widget.strong;
    final labelStyle = strong
        ? text.titleMedium
        : text.bodyMedium?.copyWith(color: AppColors.inkSoft);
    final valueStyle = (strong ? text.titleMedium : text.titleSmall)?.copyWith(
      color: widget.valueColor,
    );
    final editable = widget.onTap != null;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: note == null
                ? Text(label, style: labelStyle)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: labelStyle),
                      Text(
                        note,
                        style: text.bodySmall?.copyWith(
                          color: AppColors.inkSoft,
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(width: 12),
          // Shrinks at large text on a narrow phone rather than cut the
          // amount.
          Flexible(
            child: Align(
              alignment: Alignment.topRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(value, style: valueStyle),
                    if (editable)
                      Pencil(
                        hidden: _editing,
                        padding: const EdgeInsets.only(left: 4),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (!editable) return row;
    return Semantics(
      button: true,
      label: note == null
          ? '$label, $value. Change'
          : '$label, $value, $note. Change',
      excludeSemantics: true,
      child: InkWell(
        onTap: _editing ? null : _tap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(alignment: Alignment.centerLeft, child: row),
        ),
      ),
    );
  }
}

/// The edit pencil beside something that can be changed. It fades out
/// while that thing is being changed, keeping its space so nothing shifts.
class Pencil extends StatelessWidget {
  const Pencil({
    super.key,
    this.hidden = false,
    this.size = 16,
    this.padding = EdgeInsets.zero,
  });

  final bool hidden;
  final double size;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: AnimatedOpacity(
        opacity: hidden ? 0 : 1,
        duration: Motion.fast,
        curve: Motion.easeOut,
        child: Icon(Icons.edit_outlined, size: size, color: AppColors.inkSoft),
      ),
    );
  }
}

/// "› Tip  None": closed it's one quiet row; open, the choices sit under it
/// in a row of tiles, like an expense's icons: none, 15, 18 or 20% (each
/// with what it comes to) and a dollar amount. Picking one closes it.
class TipPicker extends StatefulWidget {
  const TipPicker({
    super.key,
    required this.tip,
    required this.baseCents,
    required this.onChanged,
  });

  final Tip tip;

  /// What a percent is taken of.
  final int baseCents;
  final ValueChanged<Tip> onChanged;

  @override
  State<TipPicker> createState() => _TipPickerState();
}

class _TipPickerState extends State<TipPicker>
    with SingleTickerProviderStateMixin {
  var _open = false;

  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.disclosure,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Motion.easeOut,
    // Flipped so closing eases out too, rather than starting slow.
    reverseCurve: Motion.easeOut.flipped,
  );

  static const _percents = [15, 18, 20];

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    _open ? _controller.forward() : _controller.reverse();
  }

  void _pick(Tip tip) {
    HapticFeedback.selectionClick();
    widget.onChanged(tip);
    _toggle();
  }

  Future<void> _amount() async {
    final tip = widget.tip;
    final cents = await showAmountSheet(
      context,
      title: 'Tip',
      initialCents: tip is TipAmount ? tip.cents : 0,
      allowZero: false,
    );
    if (cents == null || !mounted) return;
    _pick(TipAmount(cents));
  }

  String get _value => switch (widget.tip) {
    NoTip() => 'None',
    TipPercent(:final percent) =>
      '$percent% · ${formatMoney(tipAt(widget.baseCents, percent))}',
    TipAmount(:final cents) => formatMoney(cents),
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final reduced = Motion.reduced(context);
    final tip = widget.tip;
    // Kept in the tree until it has finished closing.
    final tiles = AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => _controller.isDismissed
          ? const SizedBox(width: double.infinity)
          : child!,
      child: FadeTransition(
        opacity: _curve,
        child: reduced
            ? _tiles(tip)
            : ScaleTransition(
                scale: Tween(begin: 0.95, end: 1.0).animate(_curve),
                child: _tiles(tip),
              ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          label: 'Tip, $_value',
          excludeSemantics: true,
          onTap: _toggle,
          // No ripple: the chevron turning is the feedback.
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  // Turns a quarter to point down; under reduced motion it
                  // just changes.
                  if (reduced)
                    Icon(
                      _open ? Icons.expand_more : Icons.chevron_right,
                      color: AppColors.inkSoft,
                    )
                  else
                    AnimatedRotation(
                      turns: _open ? 0.25 : 0,
                      duration: Motion.disclosure,
                      curve: Motion.easeOut,
                      child: const Icon(
                        Icons.chevron_right,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tip',
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(_value, style: text.titleSmall),
                ],
              ),
            ),
          ),
        ),
        // Under reduced motion the space just opens; the tiles still fade.
        if (reduced)
          tiles
        else
          SizeTransition(
            sizeFactor: _curve,
            alignment: Alignment.topCenter,
            child: tiles,
          ),
      ],
    );
  }

  Widget _tiles(Tip tip) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Row(
        children: [
          for (final (i, (label, amount, on, onTap)) in [
            ('None', null, tip is NoTip, () => _pick(const NoTip())),
            for (final p in _percents)
              (
                '$p%',
                formatMoney(tipAt(widget.baseCents, p)),
                tip == TipPercent(p),
                () => _pick(TipPercent(p)),
              ),
            (
              r'$',
              tip is TipAmount ? formatMoney(tip.cents) : 'Amount',
              tip is TipAmount,
              _amount,
            ),
          ].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _TipTile(
                label: label,
                amount: amount,
                on: on,
                onTap: onTap,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One tip choice: the percent, and under it what it comes to. The picked
/// one fills with ink.
class _TipTile extends StatelessWidget {
  const _TipTile({
    required this.label,
    required this.amount,
    required this.on,
    required this.onTap,
  });

  final String label;
  final String? amount;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ink = on ? NightColors.ground : AppColors.ink;
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      label: amount == null ? label : '$label, $amount',
      excludeSemantics: true,
      onTap: onTap,
      // No ripple: the tile filling is the feedback.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.fast,
          curve: Motion.easeOut,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: BoxDecoration(
            color: on ? AppColors.ink : NightColors.rule,
            borderRadius: BorderRadius.circular(12),
          ),
          // Shrinks at large text rather than cut an amount.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: text.titleSmall?.copyWith(color: ink)),
                if (amount case final a?)
                  Text(
                    a,
                    style: text.labelSmall?.copyWith(
                      color: on ? NightColors.ground : AppColors.inkSoft,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A sheet for one amount: the tip in dollars, the tax, the bill. Returns
/// the cents, or null when it's swiped away.
Future<int?> showAmountSheet(
  BuildContext context, {
  required String title,
  required int initialCents,
  bool allowZero = true,
}) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: NightColors.card,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _AmountSheet(
      title: title,
      initialCents: initialCents,
      allowZero: allowZero,
    ),
  );
}

class _AmountSheet extends StatefulWidget {
  const _AmountSheet({
    required this.title,
    required this.initialCents,
    required this.allowZero,
  });

  final String title;
  final int initialCents;
  final bool allowZero;

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  late final _amount = TextEditingController(
    text: widget.initialCents == 0
        ? ''
        : GroupThousands.group(moneyInput(widget.initialCents)),
  );
  late final _cursor = EndCursor(_amount);
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _cursor.dispose();
    super.dispose();
  }

  void _done() {
    final text = _amount.text.trim();
    final cents = text.isEmpty ? 0 : parseMoney(text);
    if (cents == null || (!widget.allowZero && cents == 0)) {
      setState(() => _error = 'Enter an amount like 4.50, up to \$99,999.99.');
      return;
    }
    Navigator.of(context).pop(cents);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              Text(widget.title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 16),
              AmountField(
                controller: _amount,
                cursor: _cursor,
                label: 'Amount',
                autofocus: true,
                error: _error,
                onSubmitted: _done,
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

/// A money field: a `$` in front, a number pad, thousands grouped.
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.cursor,
    required this.label,
    this.autofocus = false,
    this.error,
    this.onSubmitted,
    this.textInputAction = TextInputAction.done,
  });

  final TextEditingController controller;
  final EndCursor cursor;
  final String label;
  final bool autofocus;
  final String? error;
  final VoidCallback? onSubmitted;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: cursor.focus,
      onTap: cursor.onTap,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: textInputAction,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        const GroupThousands(),
      ],
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        labelText: label,
        prefixText: r'$ ',
        hintText: '0.00',
        errorText: error,
      ),
      onSubmitted: (_) => onSubmitted?.call(),
    );
  }
}

/// A name with its amount on the right, or the amount under the name when
/// it would take more than half the row. Amounts are never cut short.
class NameAndAmount extends StatelessWidget {
  const NameAndAmount({
    super.key,
    required this.name,
    required this.amount,
    this.nameStyle,
    this.amountStyle,
  });

  final String name, amount;
  final TextStyle? nameStyle, amountStyle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final nameStyle = this.nameStyle ?? text.bodyLarge;
    final amountStyle = this.amountStyle ?? text.titleMedium;
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: amount, style: amountStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final wide = painter.width;
        painter.dispose();
        if (wide + 12 > constraints.maxWidth / 2) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: nameStyle),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(amount, style: amountStyle),
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(name, style: nameStyle)),
            const SizedBox(width: 12),
            Text(amount, style: amountStyle),
          ],
        );
      },
    );
  }
}

/// Fields in a sheet: the sheet is already the card colour, so they take
/// the rule colour to stand out from it.
class SheetFields extends StatelessWidget {
  const SheetFields({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          fillColor: NightColors.rule,
        ),
      ),
      child: child,
    );
  }
}
