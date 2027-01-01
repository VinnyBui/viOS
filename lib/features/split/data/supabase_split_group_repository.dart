import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/split_group.dart';
import '../domain/split_group_repository.dart';

class SupabaseSplitGroupRepository implements SplitGroupRepository {
  SupabaseSplitGroupRepository(
    this._client, {
    this.timeout = const Duration(seconds: 15),
  });

  final SupabaseClient _client;

  /// A request that never returns gives up after this, so screens don't
  /// sit on a skeleton.
  final Duration timeout;

  /// The entries each deleted bill was linked to, by bill id. Deleting a bill
  /// clears the link, so Undo puts it back from here.
  final _unlinked = <String, List<String>>{};

  static const _offline = 'No connection. Check your internet and try again.';
  static const _noResponse = "Supabase didn't respond. Try again.";

  @override
  Future<List<SplitGroup>> loadGroups() async {
    final [groups, people, bills, shares] = await _guard(
      "Couldn't load your groups. Try again.",
      () => Future.wait([
        _client
            .from('split_groups')
            .select('id, name, settled_at')
            .order('created_at', ascending: false),
        _client
            .from('split_people')
            .select('id, group_id, is_me, name')
            .order('sort_order', ascending: true)
            .order('created_at', ascending: true),
        _client
            .from('split_bills')
            .select('id, group_id, paid_by, place, occurred_on, draft')
            .order('occurred_on', ascending: true)
            .order('created_at', ascending: true),
        _client.from('split_bill_shares').select('bill_id, person_id, cents'),
      ]),
    );

    final sharesByBill = <String, Map<String, int>>{};
    for (final row in shares) {
      (sharesByBill[row['bill_id'] as String] ??= {})[row['person_id']
          as String] = (row['cents'] as num)
          .toInt();
    }

    return [
      for (final g in groups)
        // A start cut off before its people were written leaves a group with
        // nobody in it, not even the owner. Trying again fills it in.
        if (people.any((p) => p['group_id'] == g['id']))
          SplitGroup(
            id: g['id'] as String,
            name: g['name'] as String,
            settledAt: g['settled_at'] == null
                ? null
                : DateTime.parse(g['settled_at'] as String),
            people: [
              for (final p in people)
                if (p['group_id'] == g['id'])
                  GroupPerson(
                    id: p['id'] as String,
                    name: p['name'] as String? ?? '',
                    isMe: p['is_me'] == true,
                  ),
            ],
            bills: [
              for (final b in bills)
                if (b['group_id'] == g['id'])
                  GroupBill(
                    id: b['id'] as String,
                    paidBy: b['paid_by'] as String,
                    place: b['place'] as String? ?? '',
                    date: DateTime.parse(b['occurred_on'] as String),
                    shares: sharesByBill[b['id']] ?? const {},
                    draft: (b['draft'] as Map? ?? const {})
                        .cast<String, Object?>(),
                  ),
            ],
          ),
    ];
  }

  @override
  Future<void> createGroup(
    String id, {
    required String name,
    required List<GroupPerson> people,
  }) => _guard("Couldn't start the group. Try again.", () async {
    final proceed = _whileAwaited();
    try {
      await _client.from('split_groups').upsert({
        'id': id,
        'name': name.trim(),
      });
      proceed();
      // A bulk write stores a key missing from one row as null, so every
      // row spells out every key.
      await _client.from('split_people').upsert([
        for (final (i, person) in people.indexed)
          {
            'id': person.id,
            'group_id': id,
            'is_me': person.isMe,
            'name': person.name.trim(),
            'sort_order': i,
          },
      ]);
      proceed();
      await _client
          .from('split_people')
          .delete()
          .eq('group_id', id)
          .not('id', 'in', '(${people.map((p) => p.id).join(',')})');
    } on PostgrestException {
      // Don't leave a group nobody is in. One with people may be what an
      // earlier try saved, so it stays. Only a rejection that's still being
      // waited on is cleaned up, or this could delete what a retry saved.
      try {
        proceed();
        final saved = await _client
            .from('split_people')
            .select('id')
            .eq('group_id', id)
            .limit(1);
        if (saved.isEmpty) {
          proceed();
          await _client.from('split_groups').delete().eq('id', id);
        }
      } catch (_) {}
      rethrow;
    }
  });

  @override
  Future<void> updateGroup(
    String id, {
    required String name,
    required Map<String, String> renamed,
    required List<GroupPerson> added,
    required int addAt,
    required List<String> removed,
  }) => _guard("Couldn't save the group. Try again.", () async {
    final proceed = _whileAwaited();
    await _client
        .from('split_groups')
        .update({'name': name.trim()})
        .eq('id', id);
    for (final MapEntry(:key, :value) in renamed.entries) {
      proceed();
      await _client
          .from('split_people')
          .update({'name': value.trim()})
          .eq('id', key);
    }
    if (removed.isNotEmpty) {
      proceed();
      await _client.from('split_people').delete().inFilter('id', removed);
    }
    if (added.isNotEmpty) {
      proceed();
      await _client.from('split_people').upsert([
        for (final (i, person) in added.indexed)
          {
            'id': person.id,
            'group_id': id,
            'name': person.name.trim(),
            'sort_order': addAt + i,
          },
      ]);
    }
  });

  @override
  Future<void> deleteGroup(String id) => _guard(
    "Couldn't delete the group. Try again.",
    () => _client.rpc<void>('delete_split_group', params: {'p_id': id}),
  );

  @override
  Future<String> saveBill({
    String? id,
    required String groupId,
    required String paidBy,
    required String place,
    required DateTime date,
    required Map<String, int> shares,
    required Map<String, Object?> draft,
  }) async {
    final saved = await _guard<dynamic>(
      "Couldn't save the bill. Try again.",
      () => _client.rpc<dynamic>(
        'save_split_bill',
        params: {
          'p_id': id,
          'p_group': groupId,
          'p_paid_by': paidBy,
          'p_place': place.trim(),
          'p_date': _date(date),
          'p_draft': draft,
          'p_shares': [
            for (final MapEntry(:key, :value) in shares.entries)
              {'person': key, 'cents': value},
          ],
        },
      ),
    );
    await _relink(saved as String);
    return saved;
  }

  @override
  Future<void> deleteBill(String id) =>
      _guard("Couldn't delete the bill. Try again.", () async {
        final linked = await _client
            .from('transactions')
            .select('id')
            .eq('split_bill_id', id);
        await _client.from('split_bills').delete().eq('id', id);
        if (linked.isNotEmpty) {
          _unlinked[id] = [for (final row in linked) row['id'] as String];
        }
      });

  /// Links a restored bill's entries to it again. The bill is saved by now, so
  /// a failure here isn't reported: the link only keeps search from showing
  /// the meal twice.
  Future<void> _relink(String billId) async {
    final entries = _unlinked[billId];
    if (entries == null) return;
    try {
      await _client
          .from('transactions')
          .update({'split_bill_id': billId})
          .inFilter('id', entries)
          .isFilter('split_bill_id', null)
          .timeout(timeout);
      _unlinked.remove(billId);
    } catch (_) {}
  }

  @override
  Future<void> setSettled(String groupId, {required bool settled}) => _guard(
    settled
        ? "Couldn't settle the group. Try again."
        : "Couldn't reopen the group. Try again.",
    () => _client
        .from('split_groups')
        .update({
          'settled_at': settled
              ? DateTime.now().toUtc().toIso8601String()
              : null,
        })
        .eq('id', groupId),
  );

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Throws once [_guard] has given up on the call, so a slow one sends
  /// nothing more that could land on top of the next try.
  void Function() _whileAwaited() {
    final clock = Stopwatch()..start();
    return () {
      if (clock.elapsed >= timeout) throw TimeoutException(null);
    };
  }

  /// Runs [call] and turns every way it can fail into a
  /// [SplitGroupFailure]. Server wording is never shown; [failed] says what
  /// didn't happen.
  Future<T> _guard<T>(String failed, Future<T> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on TimeoutException {
      throw const SplitGroupFailure(_noResponse);
    } on SocketException {
      throw const SplitGroupFailure(_offline);
    } on AuthException {
      throw const SplitGroupFailure('Your session ended. Sign in again.');
    } on PostgrestException {
      throw SplitGroupFailure(failed);
    } on FormatException {
      throw SplitGroupFailure(failed);
    } on TypeError {
      throw SplitGroupFailure(failed);
    }
  }
}
