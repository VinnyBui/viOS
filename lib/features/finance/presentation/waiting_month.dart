import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/finance_providers.dart';
import '../data/waiting_entries.dart';
import '../domain/finance_month.dart';
import '../domain/waiting_entry.dart';

extension WaitingMonth on WidgetRef {
  /// [financeMonthProvider] with the entries still on the phone laid over it.
  /// Read from the widget, so the tour's scoped overrides apply.
  AsyncValue<FinanceMonth> watchMonth(DateTime month) {
    final waiting = watch(waitingEntriesProvider);
    final data = watch(financeMonthProvider(month));
    final value = data.value;
    if (value == null) return data;
    final laid = value.withWaiting(waiting);
    // Not `whenData`: it drops the value kept while a month reloads.
    return identical(laid, value) ? data : AsyncData(laid);
  }
}

/// Which mark an entry on the phone gets, if any.
extension WaitingMarks on WaitingEntry {
  bool get isWaiting => !deleted && late && refused == null;

  bool get isNotSent => !deleted && refused != null;
}
