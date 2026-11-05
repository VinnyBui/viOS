import 'split_group.dart';

/// The owner's split groups and the bills in them.
///
/// Screens depend on this interface, not on Supabase. Every method throws
/// [SplitGroupFailure] with a user-facing message on failure.
abstract interface class SplitGroupRepository {
  /// Every group, newest first, with its people and bills.
  Future<List<SplitGroup>> loadGroups();

  /// Starts a group of the owner and [others], in that order. Returns its id.
  Future<String> createGroup(String name, List<String> others);

  /// Changes the group's name and who's in it. [renamed] is the new name by
  /// person id; [added] join at [addAt] in the group's order, then onwards.
  /// Someone on a bill can't be in [removed].
  Future<void> updateGroup(
    String id, {
    required String name,
    required Map<String, String> renamed,
    required List<String> added,
    required int addAt,
    required List<String> removed,
  });

  /// Deletes the group and its bills for good.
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

  /// Settles the group, which makes it read-only, or reopens it.
  Future<void> setSettled(String groupId, {required bool settled});
}

class SplitGroupFailure implements Exception {
  const SplitGroupFailure(this.message);

  final String message;

  @override
  String toString() => 'SplitGroupFailure: $message';
}
