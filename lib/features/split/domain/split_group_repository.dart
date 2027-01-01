import 'split_group.dart';

/// Screens depend on this interface, not on Supabase. Every method throws
/// [SplitGroupFailure] with a user-facing message on failure.
abstract interface class SplitGroupRepository {
  /// Newest first, with its people and bills.
  Future<List<SplitGroup>> loadGroups();

  /// Starts the group [id] with [people], the owner first. The ids are the
  /// caller's: trying again with the same ones replaces what an earlier try
  /// saved, and drops anyone no longer in [people].
  Future<void> createGroup(
    String id, {
    required String name,
    required List<GroupPerson> people,
  });

  /// Changes the group's name and who's in it. [renamed] is the new name by
  /// person id; [added] join at [addAt] in the group's order, then onwards.
  /// Their ids are the caller's, so adding one again replaces them.
  /// Someone on a bill can't be in [removed].
  Future<void> updateGroup(
    String id, {
    required String name,
    required Map<String, String> renamed,
    required List<GroupPerson> added,
    required int addAt,
    required List<String> removed,
  });

  Future<void> deleteGroup(String id);

  /// Adds a bill, or with [id] replaces that one (or puts a deleted one
  /// back, for Undo). [shares] is each person's part by person id. A
  /// settled group refuses. Returns the bill's id.
  Future<String> saveBill({
    String? id,
    required String groupId,
    required String paidBy,
    required String place,
    required DateTime date,
    required Map<String, int> shares,
    required Map<String, Object?> draft,
  });

  Future<void> deleteBill(String id);

  Future<void> setSettled(String groupId, {required bool settled});
}

class SplitGroupFailure implements Exception {
  const SplitGroupFailure(this.message);

  final String message;

  @override
  String toString() => 'SplitGroupFailure: $message';
}
