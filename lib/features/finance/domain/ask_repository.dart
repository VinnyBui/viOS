import 'ask.dart';

abstract interface class AskRepository {
  /// Whether this user has Ask. Throws [AskFailure].
  Future<AskAccess> loadAccess();

  /// Answers [question], at most [maxQuestion] characters. [today] is the
  /// phone's date. [history] is the conversation so far, oldest first; only
  /// the last [askHistory] are sent. Throws [AskFailure].
  Future<AskAnswer> ask(
    String question, {
    required DateTime today,
    List<AskExchange> history = const [],
  });

  /// Makes new and changed entries findable by meaning. Call it when Analytics
  /// opens with Ask on, without waiting on it. Never throws: keyword search
  /// works without it.
  Future<void> refreshSearch();
}

class AskFailure implements Exception {
  const AskFailure(this.error);

  final AskError error;

  String get message => error.message;

  @override
  String toString() => 'AskFailure: ${error.name}';
}
