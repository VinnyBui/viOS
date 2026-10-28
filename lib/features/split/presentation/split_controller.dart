import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_receipt_scanner.dart';
import '../domain/receipt_scanner.dart';
import '../domain/split_draft.dart';

/// The bill being split. Kept until the next split starts, so stepping
/// back and forth through the flow never loses anything.
final splitProvider = NotifierProvider<SplitController, SplitDraft>(
  SplitController.new,
);

class SplitController extends Notifier<SplitDraft> {
  /// Bumped on every new split, so a slow scan from an earlier one can't
  /// land in this one.
  int _run = 0;

  @override
  SplitDraft build() => const SplitDraft();

  /// A fresh split, typed in.
  void start(SplitMode mode) {
    _run++;
    state = SplitDraft(mode: mode);
  }

  /// A fresh split from a photo. The receipt is read in the background
  /// while the people are typed in.
  Future<void> startScan(SplitMode mode, Uint8List jpeg) async {
    final run = ++_run;
    state = SplitDraft(mode: mode, scan: const Reading());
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
