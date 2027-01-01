import 'package:vi_os/features/split/domain/split_group.dart';
import 'package:vi_os/features/split/domain/split_group_repository.dart';

class FakeSplitGroupRepository implements SplitGroupRepository {
  FakeSplitGroupRepository([List<SplitGroup> groups = const []])
    : groups = [...groups];

  List<SplitGroup> groups;

  String? failWith;

  /// Saves, then fails with this, like a save whose answer never arrived.
  String? failAfterSaving;

  void _checkAfter() {
    if (failAfterSaving case final message?) throw SplitGroupFailure(message);
  }

  var _next = 0;
  String _id(String kind) => '$kind${_next++}';

  void _check() {
    if (failWith case final message?) throw SplitGroupFailure(message);
  }

  @override
  Future<List<SplitGroup>> loadGroups() async {
    _check();
    return [...groups];
  }

  @override
  Future<void> createGroup(
    String id, {
    required String name,
    required List<GroupPerson> people,
  }) async {
    _check();
    groups = [
      SplitGroup(
        id: id,
        name: name.trim(),
        people: [
          for (final p in people)
            GroupPerson(id: p.id, name: p.name.trim(), isMe: p.isMe),
        ],
        bills: const [],
      ),
      ...groups.where((g) => g.id != id),
    ];
    _checkAfter();
  }

  @override
  Future<void> updateGroup(
    String id, {
    required String name,
    required Map<String, String> renamed,
    required List<GroupPerson> added,
    required int addAt,
    required List<String> removed,
  }) async {
    _check();
    final addedIds = {for (final p in added) p.id};
    groups = [
      for (final g in groups)
        if (g.id == id)
          SplitGroup(
            id: g.id,
            name: name.trim(),
            people: [
              for (final p in g.people)
                if (!removed.contains(p.id) && !addedIds.contains(p.id))
                  GroupPerson(
                    id: p.id,
                    name: renamed[p.id]?.trim() ?? p.name,
                    isMe: p.isMe,
                  ),
              for (final p in added) GroupPerson(id: p.id, name: p.name.trim()),
            ],
            bills: g.bills,
            settledAt: g.settledAt,
          )
        else
          g,
    ];
    _checkAfter();
  }

  @override
  Future<void> deleteGroup(String id) async {
    _check();
    groups = [...groups.where((g) => g.id != id)];
  }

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
    _check();
    final group = groups.firstWhere((g) => g.id == groupId);
    if (group.settled) {
      throw const SplitGroupFailure("Couldn't save the bill. Try again.");
    }
    final bill = GroupBill(
      id: id ?? _id('bill'),
      paidBy: paidBy,
      place: place,
      date: date,
      shares: shares,
      draft: draft,
    );
    final at = group.bills.indexWhere((b) => b.id == bill.id);
    _replace(
      group,
      bills: at < 0 ? [...group.bills, bill] : ([...group.bills]..[at] = bill),
    );
    _checkAfter();
    return bill.id;
  }

  @override
  Future<void> deleteBill(String id) async {
    _check();
    final group = groups.firstWhere((g) => g.bills.any((b) => b.id == id));
    _replace(group, bills: [...group.bills.where((b) => b.id != id)]);
  }

  @override
  Future<void> setSettled(String groupId, {required bool settled}) async {
    _check();
    final group = groups.firstWhere((g) => g.id == groupId);
    groups = [
      for (final g in groups)
        if (g.id == groupId)
          SplitGroup(
            id: g.id,
            name: g.name,
            people: g.people,
            bills: g.bills,
            settledAt: settled ? DateTime(2026, 11, 1) : null,
          )
        else
          g,
    ];
    assert(group.id == groupId);
  }

  void _replace(SplitGroup group, {required List<GroupBill> bills}) {
    groups = [
      for (final g in groups)
        if (g.id == group.id)
          SplitGroup(
            id: g.id,
            name: g.name,
            people: g.people,
            bills: bills,
            settledAt: g.settledAt,
          )
        else
          g,
    ];
  }
}
