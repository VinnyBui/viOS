import 'split_draft.dart';

/// A draft as plain JSON, for keeping a bill's split with the bill. A scan
/// in flight or finished isn't kept: the items it read are already in the
/// draft.
extension SplitDraftJson on SplitDraft {
  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'place': place,
    'items': [
      for (final i in items)
        {
          'name': i.name,
          'cents': i.cents,
          'owners': [...i.owners]..sort(),
        },
    ],
    'tax': taxCents,
    'tip': switch (tip) {
      TipPercent(:final percent) => {'percent': percent},
      TipAmount(:final cents) => {'cents': cents},
      NoTip() => null,
    },
    'discount': switch (discount) {
      DiscountPercent(:final percent) => {'percent': percent},
      DiscountAmount(:final cents) => {'cents': cents},
      NoDiscount() => null,
    },
    'people': people,
    'bill': billCents,
  };
}

/// The inverse of [SplitDraftJson.toJson]. Anything missing or odd falls
/// back to the draft's default, so an old or damaged row still opens.
SplitDraft splitDraftFromJson(Map<String, Object?> json) {
  int number(Object? v) => v is num ? v.toInt() : 0;
  Map<String, Object?>? map(Object? v) =>
      v is Map ? v.cast<String, Object?>() : null;

  final tip = map(json['tip']);
  final discount = map(json['discount']);
  final people = [for (final p in json['people'] as List? ?? const []) '$p'];
  return SplitDraft(
    mode: SplitMode.values.asNameMap()[json['mode']] ?? SplitMode.byItem,
    place: json['place'] as String? ?? '',
    items: [
      for (final raw in json['items'] as List? ?? const [])
        if (map(raw) case final i?)
          SplitItem(
            name: i['name'] as String? ?? '',
            cents: number(i['cents']),
            owners: {
              for (final o in i['owners'] as List? ?? const []) number(o),
            },
          ),
    ],
    taxCents: number(json['tax']),
    tip: switch (tip) {
      {'percent': final p} => TipPercent(number(p)),
      {'cents': final c} => TipAmount(number(c)),
      _ => SplitDraft.defaultTip,
    },
    discount: switch (discount) {
      {'percent': final p} => DiscountPercent(number(p)),
      {'cents': final c} => DiscountAmount(number(c)),
      _ => const NoDiscount(),
    },
    people: people.length < 2 ? const ['', ''] : people,
    billCents: number(json['bill']),
  );
}
