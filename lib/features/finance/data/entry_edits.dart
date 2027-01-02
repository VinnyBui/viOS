import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';

/// One field's edit.
typedef EntryChange = Transaction Function(Transaction entry);

/// By entry id. Outlives the sheet: a save can still be on its way when the
/// same entry is opened again or deleted.
final entryEditsProvider = Provider.family<EntryEdits, String>(
  (ref, id) => EntryEdits(),
);

bool sameEntry(Transaction a, Transaction b) =>
    a.categoryId == b.categoryId &&
    a.amountCents == b.amountCents &&
    a.date == b.date &&
    a.note == b.note &&
    (a.location ?? '') == (b.location ?? '');

class EntryEdits extends ChangeNotifier {
  Transaction? _saved;

  final _changes = <EntryChange>[];
  Future<void>? _tail;
  var _queued = 0;

  /// The sheet showing this entry, which says when a save fails.
  Object? viewer;

  /// Why the last save failed, and how many have.
  String? failure;
  var failures = 0;

  var _unsaved = false;

  /// What the server has, as far as this phone knows.
  Transaction get saved => _saved!;

  /// [saved] with the edits still on their way.
  Transaction get latest => _changes.fold(saved, (t, change) => change(t));

  /// Takes [row] as the entry, unless saves on their way make it old.
  void open(Transaction row) {
    if (_queued > 0) return;
    // A row not reloaded yet doesn't know Every month was just turned on.
    _saved = row.copyWith(
      repeatingId: () => row.repeatingId ?? _saved?.repeatingId,
    );
  }

  void attach(Object sheet, Transaction row) {
    open(row);
    viewer = sheet;
    _unsaved = false;
  }

  void detach(Object sheet) {
    if (viewer == sheet) viewer = null;
  }

  /// Runs [write] after the ones before it.
  Future<void> inTurn(Future<void> Function() write) {
    final before = _tail;
    _queued++;
    final result = before == null ? write() : before.then((_) => write());
    void done() {
      if (--_queued == 0) _tail = null;
    }

    _tail = result.then((_) => done(), onError: (_) => done());
    return result;
  }

  /// Writes only the field [change] changes, so no other value is sent back.
  /// Rethrows what the save threw, with [failure] saying why.
  Future<void> save(EntryChange change, FinanceRepository repository) async {
    final seen = latest;
    _changes.add(change);
    notifyListeners();
    try {
      await inTurn(() async {
        try {
          await repository.updateTransaction(change(seen), from: seen);
          _saved = change(saved);
          _unsaved = false;
        } catch (e) {
          failure = e is FinanceFailure
              ? e.message
              : "Couldn't save the change. Try again.";
          failures++;
          _unsaved = true;
          rethrow;
        }
      });
    } finally {
      _changes.remove(change);
      notifyListeners();
    }
  }

  void linked(String repeatingId) {
    _saved = saved.copyWith(repeatingId: () => repeatingId);
    notifyListeners();
  }

  /// [row] once every write on its way has finished: what to delete, and what
  /// Undo puts back.
  Future<Transaction> settled(Transaction row) async {
    open(row);
    await _tail;
    return saved.copyWith(
      repeatingId: () => row.repeatingId ?? saved.repeatingId,
    );
  }

  /// For the delete's message, so a save lost on the way isn't.
  String takeUnsavedNote() {
    final note = _unsaved ? '. Last change not saved' : '';
    _unsaved = false;
    return note;
  }
}
