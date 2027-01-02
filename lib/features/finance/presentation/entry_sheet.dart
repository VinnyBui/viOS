import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/sheet_page.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/date_pill.dart' show ordinal;
import '../../../core/widgets/press_scale.dart';
import '../data/entry_edits.dart';
import '../data/finance_providers.dart';
import '../data/waiting_entries.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import '../domain/waiting_entry.dart';
import 'add_transaction_screen.dart';
import 'amount_input.dart';
import 'category_style.dart';
import 'every_month_row.dart';
import 'waiting_month.dart';

/// One logged entry, to fix or delete. Every change saves as it's made;
/// one that fails goes back to what was saved and says so.
///
/// The trash pops with the entry as last saved, and the screen under the
/// sheet waits for any save on its way, then deletes it, so both ways of
/// deleting share one Undo.
class EntrySheet extends ConsumerStatefulWidget {
  const EntrySheet({super.key, required this.transaction});

  final Transaction transaction;

  @override
  ConsumerState<EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends ConsumerState<EntrySheet> {
  static const _badAmount = r'Enter an amount like 18.40, up to $99,999.99.';

  late final EntryEdits _edits;

  /// What the server has.
  Transaction get _saved => _edits.saved;

  /// What the screen shows: ahead of [_saved] while a save is on its way.
  Transaction get _entry => _edits.latest;

  /// The amount last put in the field, to tell it from one being typed.
  late int _shownCents;

  /// [EntryEdits.failures] already seen.
  late int _failures;

  String? _error;

  /// The repeat this entry is linked to. Its own field, so a save in flight
  /// can't drop it.
  late var _repeatingId = _saved.repeatingId;

  /// Still on the phone when opened. The server has nothing to repeat yet,
  /// so Every month is left out for the whole visit.
  late final bool _openedOnPhone;

  @override
  void initState() {
    super.initState();
    _edits = ref.read(entryEditsProvider(widget.transaction.id))
      ..attach(this, widget.transaction)
      ..addListener(_edited);
    _shownCents = _entry.amountCents;
    _failures = _edits.failures;
    _openedOnPhone = ref
        .read(waitingEntriesProvider)
        .any((e) => e.id == widget.transaction.id);
  }

  /// Null until the switch is touched.
  bool? _everyMonth;

  /// The repeats last loaded, kept while another month's load.
  List<RepeatingEntry>? _repeats;

  bool _toggling = false;

  bool _leaving = false;

  /// Set while "Stopped repeating" shows in the sheet: what its Undo resumes.
  String? _stopped;
  Timer? _barTimer;

  late final _amount = TextEditingController(
    text: GroupThousands.group(moneyInput(_entry.amountCents)),
  );

  // Rebuilds on focus so the pencil can hide while the amount is edited.
  late final _amountCursor = EndCursor(_amount, onFocusChange: _amountFocused);

  FocusNode get _amountFocus => _amountCursor.focus;

  @override
  void dispose() {
    _barTimer?.cancel();
    _edits
      ..removeListener(_edited)
      ..detach(this);
    _amount.dispose();
    _amountCursor.dispose();
    super.dispose();
  }

  DateTime get _today {
    final t = ref.read(todayProvider);
    return DateTime(t.year, t.month, t.day);
  }

  /// A save started, landed or failed, from this sheet or an earlier one.
  void _edited() {
    if (_gone) return;
    // Every month may have been turned on from an earlier visit.
    _repeatingId = _saved.repeatingId ?? _repeatingId;
    final cents = _entry.amountCents;
    if (cents != _shownCents && parseMoney(_amount.text) == _shownCents) {
      _amount.text = GroupThousands.group(moneyInput(cents));
    }
    _shownCents = cents;
    setState(() {
      if (_edits.failures == _failures) return;
      _failures = _edits.failures;
      _error = _edits.failure;
    });
  }

  Future<void> _setEveryMonth(bool on) async {
    if (_toggling) return;
    _toggling = true;
    // Read up front: this can finish after the screen is left.
    final repository = ref.read(financeRepositoryProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final persist = MediaQuery.accessibleNavigationOf(context);
    final id = _saved.id;
    setState(() {
      _everyMonth = on;
      _error = null;
    });
    // An earlier switch's Undo no longer applies.
    messenger.hideCurrentSnackBar();
    _clearBar();
    try {
      // In turn, so turning it on reads the entry as last saved.
      await _edits.inTurn(() async {
        if (on) {
          _repeatingId = await repository.startRepeating(id);
          _edits.linked(_repeatingId!);
        } else {
          await repository.stopRepeating(_repeatingId!);
        }
      });
    } catch (e) {
      _toggling = false;
      final message = e is FinanceFailure
          ? e.message
          : "Couldn't turn ${on ? 'on' : 'off'} Every month. Try again.";
      // Left already: the error line would go unseen.
      if (_gone) return _tell(messenger, message);
      setState(() {
        _everyMonth = !on;
        _error = message;
      });
      return;
    }
    _toggling = false;
    container.invalidate(financeMonthProvider);
    if (on) return;
    final stopped = _repeatingId!;
    // The sheet has no scaffold, so a snackbar would sit under it.
    if (_gone) {
      return _offerUndo(stopped, repository, container, messenger, persist);
    }
    setState(() => _stopped = stopped);
    // Screen reader users get as long as they need to reach Undo.
    if (!persist) _barTimer = Timer(Motion.undo, _clearBar);
  }

  static SnackBar _stoppedBar({
    required VoidCallback onUndo,
    required bool persist,
    Key? key,
    Animation<double>? animation,
  }) => SnackBar(
    key: key,
    animation: animation,
    content: const Text('Stopped repeating. Past entries stay.'),
    duration: Motion.undo,
    persist: persist,
    // Swiping is for the screen's own snackbars; this one may sit in a sheet.
    dismissDirection: animation == null ? null : DismissDirection.none,
    action: SnackBarAction(label: 'Undo', onPressed: onUndo),
  );

  /// On the screen under the sheet, once the sheet has gone.
  void _offerUndo(
    String repeatingId,
    FinanceRepository repository,
    ProviderContainer container,
    ScaffoldMessengerState messenger,
    bool persist,
  ) {
    if (!messenger.mounted) return;
    messenger.showSnackBar(
      _stoppedBar(
        persist: persist,
        onUndo: () => _resume(repeatingId, repository, container, messenger),
      ),
    );
  }

  void _clearBar() {
    _barTimer?.cancel();
    if (mounted && _stopped != null) setState(() => _stopped = null);
  }

  /// Undo of turning it off; the screen may be gone by now.
  Future<void> _resume(
    String repeatingId,
    FinanceRepository repository,
    ProviderContainer container,
    ScaffoldMessengerState messenger,
  ) async {
    _toggling = true;
    if (mounted) {
      setState(() {
        _everyMonth = true;
        _error = null;
      });
    }
    try {
      await _edits.inTurn(() => repository.resumeRepeating(repeatingId));
    } catch (e) {
      _toggling = false;
      final message = e is FinanceFailure
          ? e.message
          : "Couldn't turn on Every month. Try again.";
      if (_gone) return _tell(messenger, message);
      setState(() {
        _everyMonth = false;
        _error = message;
      });
      return;
    }
    _toggling = false;
    container.invalidate(financeMonthProvider);
  }

  /// Popped, even if still on its way off the screen.
  bool get _gone => !mounted || !(ModalRoute.of(context)?.isActive ?? false);

  static void _tell(ScaffoldMessengerState messenger, String message) {
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _amountFocused() {
    if (!mounted) return;
    // On the way out, closing or the trash has already taken the amount.
    if (!_amountFocus.hasFocus && !_leaving && !_gone) _commitAmount();
    setState(() {});
  }

  int? get _typedCents {
    final cents = parseMoney(_amount.text);
    return cents == 0 ? null : cents;
  }

  /// An empty or unreadable amount goes back to the saved one rather than
  /// saving nothing.
  void _commitAmount() {
    final cents = _typedCents;
    if (cents == null) {
      _amount.text = GroupThousands.group(moneyInput(_entry.amountCents));
      setState(() => _error = _badAmount);
      return;
    }
    _save((t) => t.copyWith(amountCents: cents));
  }

  Future<void> _save(EntryChange change) async {
    final before = _entry;
    final next = change(before);
    if (sameEntry(next, before)) return;
    final months = {
      for (final d in [_saved.date, before.date, next.date]) _monthOf(d),
    };
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _error = null);
    // Read up front: a save started on the way out finishes after dispose.
    final repository = ref.read(financeRepositoryProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    void reload() {
      container.invalidate(spendingHistoryProvider);
      // An edit can carry into the repeat, which every month reads.
      if (_repeatingId != null) {
        return container.invalidate(financeMonthProvider);
      }
      // Moving an entry to another month changes both months.
      for (final month in months) {
        container.invalidate(financeMonthProvider(month));
      }
    }

    try {
      await _edits.save(change, repository);
    } catch (_) {
      // The server may have taken it: a load shows what it has.
      reload();
      // A sheet still showing the entry says it there instead.
      if (_gone && (_edits.viewer == null || _edits.viewer == this)) {
        _tell(messenger, _edits.failure!);
      }
      return;
    }
    reload();
  }

  static DateTime _monthOf(DateTime d) => DateTime(d.year, d.month);

  Future<void> _pickDay() async {
    final today = _today;
    final shown = _entry.date;
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => DayDialog(
        initial: shown,
        first: DateTime(today.year - 2, today.month, today.day),
        last: today,
      ),
    );
    // OK on the day it opened with is no edit, even if that save has failed.
    if (picked != null && picked != shown) {
      _save((t) => t.copyWith(date: picked));
    }
  }

  Future<void> _editText({
    required String title,
    required String label,
    required String initial,
    required int maxLength,
    required TextCapitalization capitalization,
    required Transaction Function(Transaction entry, String text) apply,
  }) async {
    final text = await showModalBottomSheet<String>(
      context: context,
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
    if (text != null && text.trim() != initial) {
      _save((t) => apply(t, text.trim()));
    }
  }

  Future<void> _pickCategory(FinanceMonth month) async {
    final shown = _entry.categoryId;
    final picked = await showModalBottomSheet<Category>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: CategoryGrid(
          month: month,
          colors: CategoryColors(month.categories),
          selectedId: shown,
          onPick: (c) => Navigator.of(context).pop(c),
        ),
      ),
    );
    if (picked != null && picked.id != shown) {
      _save((t) => t.copyWith(categoryId: picked.id));
    }
  }

  Future<void> _delete() async {
    if (_leaving) return;
    // Nothing else can be tapped from here, Back and swipes included.
    _setLeaving(true);
    // Taken now, so the delete waits for it and Undo brings it back.
    if (_amountFocus.hasFocus) _commitAmount();
    _amountFocus.unfocus();
    // A switch still on its way decides which repeat the entry leaves with,
    // so Undo can put the link back.
    if (_toggling) {
      await _edits.inTurn(() async {});
      if (!mounted) return;
    }
    // Something opened over this sheet: popping would close that instead.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) {
      _setLeaving(false);
      return;
    }
    Navigator.of(context).pop(_saved.copyWith(repeatingId: () => _repeatingId));
  }

  void _setLeaving(bool leaving) {
    setState(() => _leaving = leaving);
    if (ModalRoute.of(context) case final SheetRoute<Object?> route) {
      route.locked.value = leaving;
    }
  }

  /// Swiped down, tapped outside or backed out of.
  void _closed() {
    if (_amountFocus.hasFocus) {
      if (_typedCents != null) {
        _commitAmount();
      } else if (_amount.text.isNotEmpty) {
        // The sheet is going, so the screen under it says so.
        _tell(ScaffoldMessenger.of(context), _badAmount);
      }
    }
    if (_stopped case final stopped?) {
      _offerUndo(
        stopped,
        ref.read(financeRepositoryProvider),
        ProviderScope.containerOf(context, listen: false),
        ScaffoldMessenger.of(context),
        MediaQuery.accessibleNavigationOf(context),
      );
      _clearBar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = ref.watch(todayProvider);
    final month = ref.watchMonth(_monthOf(_saved.date)).value;
    final onPhone = ref
        .watch(waitingEntriesProvider)
        .where((w) => w.id == _saved.id)
        .firstOrNull;
    // Sent while open: the repeat it started is only known to the server, and
    // Undo of a delete has to put the link back.
    if (_openedOnPhone) {
      _repeatingId ??= month?.transactions
          .where((t) => t.id == _saved.id)
          .firstOrNull
          ?.repeatingId;
    }
    final category = month?.loggedCategory(_entry.categoryId);
    final location = _entry.location?.trim() ?? '';
    final repeats = _repeats = month?.repeating ?? _repeats;
    final repeat = repeats?.where((r) => r.id == _repeatingId).firstOrNull;
    final everyMonth = _everyMonth ?? repeat != null;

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

    final color = category == null
        ? NightColors.rule
        : CategoryColors(month!.loggedCategories).of(category);
    final onPhoneLine =
        (onPhone?.isWaiting ?? false) || (onPhone?.isNotSent ?? false);

    final tile = IconTile(
      color: color,
      icon: category == null ? Icons.help_outline : categoryIcon(category.icon),
      iconColor: AppColors.ink,
      size: 48,
      radius: 12,
    );
    final trash = IconButton(
      tooltip: 'Delete entry',
      color: AppColors.seal,
      icon: const Icon(Icons.delete_outline),
      onPressed: _delete,
    );
    final placeStyle = theme.textTheme.bodyLarge?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final names = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Only the location: the category is right below.
        if (location.isNotEmpty) Text(location, style: placeStyle),
        _CategoryPill(
          category: category,
          color: color,
          onTap: month == null ? null : () => _pickCategory(month),
        ),
      ],
    );
    final header = Padding(
      padding: const EdgeInsets.only(left: 24, right: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Beside the tile, large text would break words in the middle,
          // so the names take the full width under it.
          final room = constraints.maxWidth - 48 - 12 - 48;
          final stacked =
              _longestWord(context, location, placeStyle) > room ||
              _longestWord(
                    context,
                    category?.name ?? 'No category',
                    _CategoryPill.style(theme),
                  ) >
                  room - _CategoryPill.chrome;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [tile, trash],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: names,
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              tile,
              const SizedBox(width: 12),
              Expanded(child: names),
              trash,
            ],
          );
        },
      ),
    );

    final details = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: _DetailRows(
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
              apply: (t, text) =>
                  t.copyWith(location: () => text.isEmpty ? null : text),
            ),
          ),
          _DetailRow(
            icon: Icons.notes,
            label: 'Note',
            value: _entry.note,
            empty: 'Add a note',
            onTap: () => _editText(
              title: 'Note',
              label: 'What was it?',
              initial: _entry.note,
              maxLength: 200,
              capitalization: TextCapitalization.sentences,
              apply: (t, text) => t.copyWith(note: text),
            ),
          ),
          if (!_openedOnPhone)
            EveryMonthRow(
              on: everyMonth,
              detail:
                  'Due the '
                  '${ordinal(repeat?.dayOfMonth ?? _saved.date.day)} '
                  'each month',
              onChanged: repeats == null ? null : _setEveryMonth,
            ),
        ],
      ),
    );

    final reduced = Motion.reduced(context);

    return PopScope(
      canPop: !_leaving,
      // Leaving while typing still saves what was typed.
      onPopInvokedWithResult: (didPop, result) {
        if (didPop && result == null) _closed();
      },
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: 'Entry',
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            top: false,
            child: GestureDetector(
              // Tapping off the amount finishes editing it.
              behavior: HitTestBehavior.translucent,
              onTap: _amountFocus.unfocus,
              child: LayoutBuilder(
                builder: (context, box) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            header,
                            Padding(
                              padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                              child: _AmountField(
                                controller: _amount,
                                cursor: _amountCursor,
                              ),
                            ),
                            details,
                            // The error line opens smoothly; under reduced
                            // motion it just appears.
                            if (reduced)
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
                                padding: const EdgeInsets.fromLTRB(
                                  24,
                                  12,
                                  24,
                                  0,
                                ),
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
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: AppColors.inkSoft,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            AnimatedSwitcher(
                              duration: Motion.fast,
                              child: _PhoneStatus(
                                key: ValueKey((
                                  onPhone?.isWaiting,
                                  onPhone?.refused,
                                )),
                                entry: onPhone,
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                24,
                                !onPhoneLine && _saved.wallet != null ? 8 : 12,
                                24,
                                0,
                              ),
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
                    // Takes its own room under the entry, so it covers nothing.
                    // Short of room, it scrolls in half of it, Undo in view.
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: box.maxHeight / 2),
                      child: SingleChildScrollView(
                        reverse: true,
                        child: AnimatedSwitcher(
                          duration: Motion.medium,
                          reverseDuration: Motion.fast,
                          switchInCurve: Motion.easeOut,
                          switchOutCurve: Motion.easeOut,
                          transitionBuilder: (child, animation) {
                            final faded = FadeTransition(
                              opacity: animation,
                              child: child,
                            );
                            return reduced
                                ? faded
                                : SizeTransition(
                                    sizeFactor: animation,
                                    child: faded,
                                  );
                          },
                          layoutBuilder: (current, previous) =>
                              current ??
                              previous.lastOrNull ??
                              const SizedBox.shrink(),
                          child: switch (_stopped) {
                            null => null,
                            final stopped => _stoppedBar(
                              key: ValueKey(stopped),
                              persist: false,
                              animation: kAlwaysCompleteAnimation,
                              onUndo: () {
                                final messenger = ScaffoldMessenger.of(context);
                                final container = ProviderScope.containerOf(
                                  context,
                                  listen: false,
                                );
                                _clearBar();
                                _resume(
                                  stopped,
                                  ref.read(financeRepositoryProvider),
                                  container,
                                  messenger,
                                );
                              },
                            ),
                          },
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
    );
  }
}

/// The width of the widest word in [words]: narrower than this, it breaks.
double _longestWord(BuildContext context, String words, TextStyle? style) {
  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  );
  var widest = 0.0;
  for (final word in words.split(' ')) {
    painter
      ..text = TextSpan(text: word, style: style)
      ..layout();
    if (painter.width > widest) widest = painter.width;
  }
  painter.dispose();
  return widest;
}

/// Why the entry is still only on this phone, or nothing.
class _PhoneStatus extends StatelessWidget {
  const _PhoneStatus({super.key, required this.entry});

  final WaitingEntry? entry;

  @override
  Widget build(BuildContext context) {
    final refused = (entry?.isNotSent ?? false) ? entry!.refused : null;
    if (refused == null && !(entry?.isWaiting ?? false)) {
      return const SizedBox(width: double.infinity);
    }
    final text = Theme.of(context).textTheme;
    final color = refused == null ? AppColors.inkSoft : AppColors.seal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      // The icon is inline, so it stays by the words when they wrap.
      child: Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: EdgeInsets.only(right: refused == null ? 6 : 8),
                child: Icon(
                  refused == null ? Icons.schedule : Icons.error_outline,
                  size: refused == null ? 13 : 18,
                  color: color,
                ),
              ),
            ),
            TextSpan(text: refused ?? "Waiting. Sends when you're online."),
          ],
        ),
        textAlign: TextAlign.center,
        style: (refused == null ? text.bodySmall : text.bodyMedium)?.copyWith(
          color: color,
        ),
      ),
    );
  }
}

/// The amount, with a pencil right after it that puts the cursor in it.
class _AmountField extends StatelessWidget {
  const _AmountField({required this.controller, required this.cursor});

  final TextEditingController controller;
  final EndCursor cursor;

  static const _pencil = 48.0, _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          // Never cut an amount short: the type shrinks until the whole of
          // it fits beside the pencil.
          final room = constraints.maxWidth - _pencil - _gap;
          // The field is a little wider than its text: the cursor.
          final fit = room - 8;
          final full = theme.textTheme.displaySmall!.copyWith(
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
            children: [
              // Outside the field so it shows even while the field is empty.
              Text(r'$', style: style),
              Flexible(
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
                      style: style,
                      decoration: InputDecoration(
                        filled: false,
                        isDense: true,
                        // A 48dp target around the 44dp line.
                        contentPadding: const EdgeInsets.symmetric(vertical: 2),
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
              const SizedBox(width: _gap),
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

  /// Everything in the pill but the name: padding, tile, gaps and chevron.
  static const chrome = 4.0 + 24 + 8 + 4 + 18 + 10;

  static TextStyle? style(ThemeData theme) => theme.textTheme.labelLarge
      ?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = category;
    final name = c?.name ?? 'No category';
    return Semantics(
      button: true,
      label: 'Category, $name. Change',
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9999),
          // A 48dp target around a 32dp pill.
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Container(
              constraints: const BoxConstraints(minHeight: 32),
              padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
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
                    size: 24,
                    radius: 9999,
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: Text(name, style: style(theme))),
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

/// Hairline rows straight on the sheet, ruled above and below.
class _DetailRows extends StatelessWidget {
  const _DetailRows({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    const rule = BorderSide(color: NightColors.rule);
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: rule, bottom: rule),
      ),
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
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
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
                final labelWidth = _longestWord(context, label, labelStyle);
                // Icon, chevron and the gaps between.
                final room = constraints.maxWidth - labelWidth - 72;
                final stacked =
                    labelWidth > constraints.maxWidth * 0.4 ||
                    _longestWord(context, value, valueText.style) > room;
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
