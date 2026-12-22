import 'package:vi_os/features/finance/domain/ask.dart';
import 'package:vi_os/features/finance/domain/ask_repository.dart';

/// Ask in memory. Set [next] to what it should answer, [failWith] to make
/// every call fail that way (refresh just does nothing), and [hold] to keep a
/// question waiting.
class FakeAskRepository implements AskRepository {
  FakeAskRepository({
    this.enabled = true,
    this.next = const AskAnswer(text: 'You spent \$77.50 on eating out.'),
  });

  bool enabled;
  AskAnswer next;
  AskError? failWith;
  Future<void>? hold;

  /// Every question asked, with the history sent along.
  final asked =
      <({String question, DateTime today, List<AskExchange> history})>[];
  int refreshes = 0;

  void _check() {
    if (failWith case final error?) throw AskFailure(error);
  }

  @override
  Future<AskAccess> loadAccess() async {
    _check();
    return AskAccess(enabled: enabled);
  }

  @override
  Future<AskAnswer> ask(
    String question, {
    required DateTime today,
    List<AskExchange> history = const [],
  }) async {
    asked.add((
      question: question,
      today: today,
      history: history.length > askHistory
          ? history.sublist(history.length - askHistory)
          : [...history],
    ));
    await hold;
    _check();
    if (!enabled) throw const AskFailure(AskError.accessOff);
    return next;
  }

  @override
  Future<void> refreshSearch() async {
    if (failWith == null && enabled) refreshes++;
  }
}
