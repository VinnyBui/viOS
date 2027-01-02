import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/date_pill.dart' show ordinal;
import '../../../core/widgets/press_in.dart';
import '../../../core/widgets/press_scale.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/entry_edits.dart';
import '../data/finance_providers.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import 'category_style.dart';
import 'titled_message.dart';

/// Every repeating entry, from Settings. A tap opens the entry logged last,
/// where the switch and edits live; a swipe left stops it repeating.
class RepeatingScreen extends ConsumerStatefulWidget {
  const RepeatingScreen({super.key});

  @override
  ConsumerState<RepeatingScreen> createState() => _RepeatingScreenState();
}

class _RepeatingScreenState extends ConsumerState<RepeatingScreen> {
  /// Stopped by a swipe: gone before the server confirms, back if it refuses.
  final _stopped = <String>{};

  bool _opening = false;

  Future<void> _stop(RepeatingEntry repeat) async {
    final repository = ref.read(financeRepositoryProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final persist = MediaQuery.accessibleNavigationOf(context);
    setState(() => _stopped.add(repeat.id));
    try {
      await repository.stopRepeating(repeat.id);
    } catch (e) {
      // A swiped row has to leave the tree before it can come back, even
      // when the failure is instant.
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) setState(() => _stopped.remove(repeat.id));
      _tell(messenger, e, "Couldn't turn off Every month. Try again.");
      return;
    }
    container.invalidate(financeMonthProvider);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Stopped repeating. Past entries stay.'),
          duration: Motion.undo,
          // Screen reader users get as long as they need to reach Undo.
          persist: persist,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                await repository.resumeRepeating(repeat.id);
              } catch (e) {
                _tell(messenger, e, "Couldn't turn on Every month. Try again.");
                return;
              }
              if (mounted) setState(() => _stopped.remove(repeat.id));
              container.invalidate(financeMonthProvider);
            },
          ),
        ),
      );
  }

  Future<void> _open(RepeatingEntry repeat) async {
    if (_opening) return;
    _opening = true;
    try {
      final repository = ref.read(financeRepositoryProvider);
      final messenger = ScaffoldMessenger.of(context);
      final Transaction? entry;
      try {
        entry = await repository.newestRepeatLog(repeat.id);
      } catch (e) {
        _tell(messenger, e, "Couldn't open it. Try again.");
        return;
      }
      // Left while it was loading: don't open over wherever they went.
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (entry == null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Nothing logged for this one yet.')),
          );
        return;
      }
      final deleted = await context.push<Transaction>(
        Routes.entry,
        extra: entry,
      );
      if (deleted != null && mounted) await _delete(deleted);
    } finally {
      _opening = false;
    }
  }

  /// The entry sheet's trash, with the same Undo as on Home.
  Future<void> _delete(Transaction t) async {
    final repository = ref.read(financeRepositoryProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final persist = MediaQuery.accessibleNavigationOf(context);
    final place = t.location?.trim() ?? '';
    final name = place.isNotEmpty
        ? place
        : ref
                  .read(financeMonthProvider(ref.read(thisMonthProvider)))
                  .value
                  ?.loggedCategory(t.categoryId)
                  ?.name ??
              'No category';
    final edits = container.read(entryEditsProvider(t.id));
    final Transaction newest;
    try {
      newest = await edits.settled(t);
      await repository.deleteTransaction(t.id);
    } catch (e) {
      _tell(messenger, e, "Couldn't delete it. Try again.");
      return;
    }
    final unsaved = edits.takeUnsavedNote();
    container.invalidate(financeMonthProvider);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: TitledMessage(
            'Deleted ${formatMoney(newest.amountCents)} · $name$unsaved',
            title: name,
          ),
          duration: Motion.undo,
          persist: persist,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                await repository.restoreTransaction(newest);
              } catch (e) {
                _tell(messenger, e, "Couldn't put it back. Try again.");
                return;
              }
              container.invalidate(financeMonthProvider);
            },
          ),
        ),
      );
  }

  static void _tell(
    ScaffoldMessengerState messenger,
    Object error,
    String fallback,
  ) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(error is FinanceFailure ? error.message : fallback),
      ),
    );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = financeMonthProvider(ref.watch(thisMonthProvider));
    // Once fresh data leaves a stopped one out, there's nothing to hide: it
    // shows again if it's turned back on.
    ref.listen(provider, (_, next) {
      final month = next.value;
      if (month == null || next.isLoading || next.hasError) return;
      final active = {for (final r in month.repeating) r.id};
      _stopped.removeWhere((id) => !active.contains(id));
    });
    final data = ref.watch(provider);

    final Widget body;
    if (data.value case final month?) {
      final repeats =
          [
            for (final r in month.repeating)
              if (!_stopped.contains(r.id)) r,
          ]..sort((a, b) {
            final byDay = a.dayOfMonth - b.dayOfMonth;
            if (byDay != 0) return byDay;
            return month
                .repeatTitle(a)
                .toLowerCase()
                .compareTo(month.repeatTitle(b).toLowerCase());
          });
      final colors = CategoryColors(month.categories);
      body = repeats.isEmpty
          ? const _Empty()
          : Column(
              children: [
                for (final r in repeats)
                  _RepeatRow(
                    key: ValueKey(r.id),
                    repeat: r,
                    title: month.repeatTitle(r),
                    category: month.category(r.categoryId),
                    colors: colors,
                    onOpen: () => _open(r),
                    onStop: () => _stop(r),
                  ),
              ],
            );
    } else if (data.hasError && !data.isLoading) {
      body = _Error(onRetry: () => ref.invalidate(provider));
    } else {
      body = _Loading(onRetry: () => ref.invalidate(provider));
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      tooltip: 'Back',
                      color: AppColors.ink,
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      icon: const Icon(Icons.arrow_back, size: 24),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  // Shrinks at large text rather than breaking a word.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Repeating entries',
                      style: theme.textTheme.headlineLarge,
                    ),
                  ),
                ),
                body,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RepeatRow extends StatelessWidget {
  const _RepeatRow({
    super.key,
    required this.repeat,
    required this.title,
    required this.category,
    required this.colors,
    required this.onOpen,
    required this.onStop,
  });

  final RepeatingEntry repeat;
  final String title;

  /// Null when it isn't in this month's budget.
  final Category? category;
  final CategoryColors colors;
  final VoidCallback onOpen, onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = category;
    final meta = c == null
        ? "Category not in this month's budget"
        : '${c.name} · '
              '${c.group == BudgetGroup.income ? 'Expected' : 'Due'} '
              'the ${ordinal(repeat.dayOfMonth)}';
    final amountText = formatMoney(repeat.amountCents);
    final amountStyle = theme.textTheme.titleMedium;
    final amount = Text(amountText, style: amountStyle);

    return Dismissible(
      key: ValueKey(repeat.id),
      direction: DismissDirection.endToStart,
      // A buzz as the drag passes the point where letting go stops it.
      onUpdate: (details) {
        if (details.reached && !details.previousReached) {
          HapticFeedback.mediumImpact();
        }
      },
      onDismissed: (_) => onStop(),
      background: const DeleteTile(),
      // One node: the row's words and what can be done to it.
      child: MergeSemantics(
        child: Semantics(
          button: true,
          onTap: onOpen,
          onTapHint: 'Open',
          customSemanticsActions: {
            const CustomSemanticsAction(label: 'Stop repeating'): onStop,
          },
          // Opaque, so the tile only shows once the row moves.
          child: Material(
            color: NightColors.ground,
            child: PressIn(
              onTap: onOpen,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: NightColors.rule)),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // A big amount at large text would squeeze the title to
                    // nothing, so it moves under it instead of being cut.
                    final width = (TextPainter(
                      text: TextSpan(text: amountText, style: amountStyle),
                      textDirection: TextDirection.ltr,
                      textScaler: MediaQuery.textScalerOf(context),
                      maxLines: 1,
                    )..layout()).width;
                    final stacked = width > constraints.maxWidth * 0.4;

                    return Row(
                      crossAxisAlignment: stacked
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        IconTile(
                          color: c == null ? NightColors.rule : colors.of(c),
                          icon: c == null
                              ? Icons.help_outline
                              : categoryIcon(c.icon),
                          iconColor: AppColors.ink,
                          size: 40,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: theme.textTheme.bodyLarge),
                              Text(
                                meta,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: c == null
                                      ? AppColors.inkMuted
                                      : AppColors.inkSoft,
                                ),
                              ),
                              if (stacked) ...[
                                const SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: amount,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!stacked) ...[const SizedBox(width: 12), amount],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        children: [
          Text(
            'No repeating entries yet',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Text(
            'Open an entry and turn on Every month. It will show as due a '
            'week before its day each month.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: AppColors.inkSoft,
            ),
          ),
        ],
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        children: [
          Semantics(
            liveRegion: true,
            // The repository's message is about the month, not this list.
            child: Text(
              "Couldn't load your repeating entries.",
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          const SizedBox(height: 20),
          PressScale(
            child: OutlinedButton(
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Skeleton(
      label: 'Loading your repeating entries',
      onRetry: onRetry,
      child: Column(
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Row(
                children: [
                  const SkeletonBox(width: 40, height: 40, radius: 12),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonText(style: text.bodyLarge, width: 120),
                        SkeletonText(style: text.bodySmall, width: 96),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const SkeletonBox(width: 64, height: 16),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
