import 'ask.dart';

abstract interface class AskRepository {
  Future<AskAccess> loadAccess();

  Future<AskAnswer> ask(
    String question, {
    required DateTime today,
    List<AskExchange> history = const [],
  });

  Future<void> refreshSearch();
}

class AskFailure implements Exception {
  const AskFailure(this.error);

  final AskError error;

  String get message => error.message;

  @override
  String toString() => 'AskFailure: ${error.name}';
}
