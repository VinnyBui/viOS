import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/motion.dart';
import '../data/entry_edits.dart';
import '../data/finance_providers.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import 'titled_message.dart';

/// Deletes [t] at once and offers Undo. [hide] takes it off the list before
/// the server confirms; [unhide] puts it back if that fails or on Undo. Both
/// are called even after the screen is left, so they check for that. Saves of
/// [t] still on their way go first.
Future<void> deleteEntry(
  BuildContext context,
  Transaction t, {
  required String? categoryName,
  required VoidCallback hide,
  required VoidCallback unhide,
}) async {
  // Read up front: Undo can be tapped after the screen is gone.
  final container = ProviderScope.containerOf(context, listen: false);
  final repository = container.read(financeRepositoryProvider);
  final edits = container.read(entryEditsProvider(t.id));
  var newest = t;
  final messenger = ScaffoldMessenger.of(context);
  final persist = MediaQuery.accessibleNavigationOf(context);
  final place = t.location?.trim() ?? '';
  final name = place.isNotEmpty ? place : categoryName ?? 'No category';
  void refresh() => container
    ..invalidate(
      financeMonthProvider(DateTime(newest.date.year, newest.date.month)),
    )
    ..invalidate(spendingHistoryProvider);
  void tell(String message) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> restore() async {
    try {
      await repository.restoreTransaction(newest);
    } catch (e) {
      tell(
        e is FinanceFailure ? e.message : "Couldn't put it back. Try again.",
      );
      return;
    }
    unhide();
    refresh();
  }

  hide();
  var unsaved = '';
  try {
    newest = await edits.settled(t);
    unsaved = edits.takeUnsavedNote();
    await repository.deleteTransaction(t.id);
  } catch (e) {
    // A swiped row has to leave the tree before it can come back, even
    // when the failure is instant.
    await WidgetsBinding.instance.endOfFrame;
    unhide();
    tell(e is FinanceFailure ? e.message : "Couldn't delete it. Try again.");
    return;
  }
  refresh();
  if (!messenger.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: TitledMessage(
          'Deleted ${formatMoney(newest.amountCents)} · $name$unsaved',
          title: name,
        ),
        duration: Motion.undo,
        // Screen reader users get as long as they need to reach Undo.
        persist: persist,
        action: SnackBarAction(label: 'Undo', onPressed: restore),
      ),
    );
}
