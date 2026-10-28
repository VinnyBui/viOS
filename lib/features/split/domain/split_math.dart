/// The bill math. Everything is whole cents, and every split hands out
/// exactly the cents it was given: leftover cents go to the largest
/// remainders, ties to whoever comes first, so the shares always add up to
/// the bill.
library;

/// Splits [total] in proportion to [weights]. With no weight at all it
/// splits evenly.
List<int> allocate(int total, List<int> weights) {
  final n = weights.length;
  if (n == 0) return const [];
  final sum = weights.fold(0, (a, b) => a + b);
  if (sum == 0) return allocate(total, List.filled(n, 1));
  final shares = [for (final w in weights) total * w ~/ sum];
  final rest = [for (var i = 0; i < n; i++) total * weights[i] % sum];
  var left = total - shares.fold(0, (a, b) => a + b);
  final order = List.generate(n, (i) => i)
    ..sort((a, b) => rest[b] != rest[a] ? rest[b] - rest[a] : a - b);
  for (final i in order) {
    if (left == 0) break;
    shares[i]++;
    left--;
  }
  return shares;
}

/// [total] split [people] ways. The odd cents go to the first person, who
/// is the owner: they paid the bill, so they cover the rounding.
List<int> splitEven(int total, int people) {
  if (people <= 0) return const [];
  final each = total ~/ people;
  return [total - each * (people - 1), for (var i = 1; i < people; i++) each];
}

/// One person's part of an itemised bill.
class Share {
  const Share({
    required this.itemsCents,
    required this.taxCents,
    required this.tipCents,
    this.discountCents = 0,
  });

  final int itemsCents, taxCents, tipCents;

  /// Their part of a discount on the whole bill.
  final int discountCents;

  int get totalCents => itemsCents - discountCents + taxCents + tipCents;
}

/// Each item split between the people on it, tax and a bill discount by
/// each person's share of the items, and the tip evenly.
///
/// [owners] holds, per item, the indexes of the people who had it. An item
/// with no one on it is left out, along with its part of the tax and
/// discount, so the shares grow as items are assigned and add up to the
/// bill once every item has someone.
List<Share> splitByItem({
  required List<int> itemCents,
  required List<Set<int>> owners,
  required int people,
  required int taxCents,
  required int tipCents,
  int discountCents = 0,
}) {
  final items = List.filled(people, 0);
  var subtotal = 0, assigned = 0;
  for (var i = 0; i < itemCents.length; i++) {
    subtotal += itemCents[i];
    final who = owners[i].where((p) => p >= 0 && p < people).toList()..sort();
    if (who.isEmpty) continue;
    assigned += itemCents[i];
    final parts = allocate(itemCents[i], List.filled(who.length, 1));
    for (var k = 0; k < who.length; k++) {
      items[who[k]] += parts[k];
    }
  }
  int pool(int cents) =>
      subtotal == 0 ? cents : (cents * assigned / subtotal).round();
  final tax = allocate(pool(taxCents), items);
  final discount = allocate(pool(discountCents), items);
  final tip = allocate(tipCents, List.filled(people, 1));
  return [
    for (var p = 0; p < people; p++)
      Share(
        itemsCents: items[p],
        taxCents: tax[p],
        tipCents: tip[p],
        discountCents: discount[p],
      ),
  ];
}

/// The tip on [baseCents] at [percent], to the nearest cent.
int tipAt(int baseCents, int percent) => (baseCents * percent / 100).round();

/// The shortest initials that still tell everyone apart: Anna and Alex
/// are An and Al, Dan and Dave are Dan and Dav, Ben is B. When three
/// letters still match, the first letter of each word: Vic T and Vic B are
/// VT and VB. A blank name shows its place in the list, so Person 4 is 4.
/// The owner is always Me.
List<String> uniqueInitials(List<String> names) {
  String key(String s) => s.trim().toLowerCase();
  final keys = [for (final n in names) key(n)];
  String words(String name) => [
    for (final w in name.trim().split(RegExp(r'\s+')))
      if (w.isNotEmpty) w[0].toUpperCase(),
  ].take(3).join();
  final out = <String>[];
  for (var i = 0; i < names.length; i++) {
    final name = names[i].trim();
    if (i == 0) {
      out.add('Me');
      continue;
    }
    if (name.isEmpty) {
      out.add('${i + 1}');
      continue;
    }
    final letters = name.replaceAll(RegExp(r'\s'), '');
    var length = 1;
    bool clashes(int l) {
      final mine = keys[i].replaceAll(RegExp(r'\s'), '');
      for (var j = 1; j < names.length; j++) {
        if (j == i || keys[j].isEmpty) continue;
        final theirs = keys[j].replaceAll(RegExp(r'\s'), '');
        if (theirs.startsWith(mine.substring(0, l.clamp(0, mine.length)))) {
          return true;
        }
      }
      return false;
    }

    while (length < 3 && length < letters.length && clashes(length)) {
      length++;
    }
    if (!clashes(length)) {
      out.add(
        letters[0].toUpperCase() + letters.substring(1, length).toLowerCase(),
      );
      continue;
    }
    final mine = words(name);
    final shared = [
      for (var j = 1; j < names.length; j++)
        if (j != i && keys[j].isNotEmpty && words(names[j]) == mine) j,
    ].isNotEmpty;
    // Even the first letters of each word match (Chris and Christine, or
    // Vicent T and Vicky T): the first letter and their place in the list,
    // so each face stays one glance.
    out.add(shared ? '${letters[0].toUpperCase()}${i + 1}' : mine);
  }
  // Two different rules can still land on the same letters (Vt and VT):
  // those fall back to letter and place too.
  for (var i = 1; i < out.length; i++) {
    final same = [
      for (var j = 1; j < out.length; j++)
        if (out[j].toLowerCase() == out[i].toLowerCase()) j,
    ];
    if (same.length < 2) continue;
    for (final j in same) {
      out[j] = '${names[j].trim()[0].toUpperCase()}${j + 1}';
    }
  }
  return out;
}
