import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../fitness/domain/fitness.dart' show newId;
import '../data/supabase_receipt_scanner.dart';
import '../domain/receipt_scanner.dart';
import '../domain/split_draft.dart';

/// The bill being split. Kept until the next split starts, so stepping
/// back and forth through the flow never loses anything.
final splitProvider = NotifierProvider<SplitController, SplitDraft>(
  SplitController.new,
);

/// The group a split in progress is going into. Without one, a split is
/// just the math and nothing is saved.
class BillTarget {
  BillTarget({
    required this.groupId,
    required this.groupName,
    required this.personIds,
    required this.paidBy,
    this.billId,
    this.date,
  }) : saveId = billId ?? newId();

  final String groupId, groupName;

  /// The group person behind each index in [SplitDraft.people].
  final List<String> personIds;

  /// A [personIds] entry.
  final String paidBy;

  /// The bill being edited, with the [date] it keeps; null for a new one.
  final String? billId;
  final DateTime? date;

  /// Sent with every try at saving, so a save that reached the server
  /// without answering isn't added twice.
  final String saveId;
}

final billTargetProvider = NotifierProvider<BillTargetChoice, BillTarget?>(
  BillTargetChoice.new,
);

class BillTargetChoice extends Notifier<BillTarget?> {
  @override
  BillTarget? build() => null;

  void choose(BillTarget? target) => state = target;
}

class SplitController extends Notifier<SplitDraft> {
  /// Bumped on every new split, so a slow scan from an earlier one can't
  /// land in this one.
  int _run = 0;

  @override
  SplitDraft build() => const SplitDraft();

  /// A fresh split, typed in. A group's bill starts with its [people].
  void start(SplitMode mode, {List<String>? people}) {
    _run++;
    state = SplitDraft(mode: mode, people: people ?? const ['', '']);
  }

  /// Splits the bill so far evenly instead of by item. Any items already
  /// there become the bill, and the tip stays what it came to.
  void useEvenly() {
    final draft = state;
    state = draft.items.isEmpty
        ? draft.copyWith(mode: SplitMode.even)
        : draft.copyWith(
            mode: SplitMode.even,
            billCents: draft.beforeTipCents,
            tip: draft.tipCents == 0
                ? const NoTip()
                : TipAmount(draft.tipCents),
          );
  }

  /// Back to splitting by item; the items were never touched.
  void useByItem() => state = state.copyWith(mode: SplitMode.byItem);

  void load(SplitDraft draft) {
    _run++;
    state = draft;
  }

  /// A fresh split from a photo. The receipt is read in the background
  /// while the people are typed in.
  Future<void> startScan(
    SplitMode mode,
    Uint8List jpeg, {
    List<String>? people,
  }) async {
    final run = ++_run;
    state = SplitDraft(
      mode: mode,
      scan: const Reading(),
      people: people ?? const ['', ''],
    );
    try {
      final receipt = await ref.read(receiptScannerProvider).scan(jpeg);
      if (run == _run) state = state.withReceipt(receipt);
    } on ScanFailure catch (e) {
      if (run == _run) state = state.copyWith(scan: ScanFailed(e.message));
    } catch (_) {
      if (run == _run) {
        state = state.copyWith(
          scan: const ScanFailed(
            "Couldn't read this receipt. Type the items in instead.",
          ),
        );
      }
    }
  }

  /// Stops waiting for the receipt and types the items in instead. Any
  /// answer still on its way is dropped.
  void stopScan() {
    _run++;
    state = state.copyWith(scan: const NotScanned());
  }

  void setPeopleCount(int count) {
    final n = count.clamp(2, SplitDraft.maxPeople);
    final people = [
      for (var i = 0; i < n; i++)
        i < state.people.length ? state.people[i] : '',
    ];
    // People taken off the end come off the items they had.
    final items = [
      for (final item in state.items)
        item.copyWith(owners: {...item.owners.where((p) => p < n)}),
    ];
    state = state.copyWith(people: people, items: items);
  }

  void setName(int person, String name) {
    if (person <= 0 || person >= state.people.length) return;
    state = state.copyWith(people: [...state.people]..[person] = name);
  }

  void setPlace(String place) => state = state.copyWith(place: place);

  void addItem(String name, int cents) => state = state.copyWith(
    items: [
      ...state.items,
      SplitItem(name: name, cents: cents),
    ],
  );

  void updateItem(int index, String name, int cents) => state = state.copyWith(
    items: [...state.items]
      ..[index] = state.items[index].copyWith(name: name, cents: cents),
  );

  void removeItem(int index) =>
      state = state.copyWith(items: [...state.items]..removeAt(index));

  /// Puts a removed item back where it was, with whoever had it.
  void restoreItem(int index, SplitItem item) => state = state.copyWith(
    items: [...state.items]..insert(index.clamp(0, state.items.length), item),
  );

  void setTax(int cents) => state = state.copyWith(taxCents: cents);

  void setTip(Tip tip) => state = state.copyWith(tip: tip);

  void setDiscount(Discount discount) =>
      state = state.copyWith(discount: discount);

  void setBill(int cents) => state = state.copyWith(billCents: cents);

  /// Puts [person] on [item] or takes them off.
  void setOwner(int item, int person, {required bool on}) {
    final current = state.items[item];
    if (current.owners.contains(person) == on) return;
    final owners = {...current.owners};
    on ? owners.add(person) : owners.remove(person);
    state = state.copyWith(
      items: [...state.items]..[item] = current.copyWith(owners: owners),
    );
  }
}
