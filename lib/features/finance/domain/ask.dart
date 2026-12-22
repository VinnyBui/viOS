library;

import 'finance_month.dart';

const maxQuestion = 500;

const askHistory = 3;

class AskAccess {
  const AskAccess({required this.enabled});

  static const off = AskAccess(enabled: false);

  final bool enabled;
}

class AskExchange {
  const AskExchange({required this.question, required this.answer});

  final String question;
  final String answer;
}

enum AskMatch { exact, closest, none }

sealed class AskResult {
  const AskResult();
}

final class AskEntry extends AskResult {
  const AskEntry({
    required this.transaction,
    required this.category,
    this.matchedItem,
  });

  final Transaction transaction;

  /// Its category, removed ones included; budgetCents is 0.
  final Category category;

  final String? matchedItem;
}

/// A group bill that was split but never logged ("Split only"); it opens its
/// group and counts towards no total.
final class AskSplit extends AskResult {
  const AskSplit({
    required this.billId,
    required this.groupId,
    required this.place,
    required this.date,
    required this.myShareCents,
    required this.billTotalCents,
    this.matchedItem,
  });

  final String billId;
  final String groupId;

  final String place;
  final DateTime date;
  final int myShareCents;
  final int billTotalCents;

  final String? matchedItem;
}

class AskAnswer {
  const AskAnswer({
    required this.text,
    this.results = const [],
    this.match = AskMatch.none,
  });

  static const unchecked = "Here's what I found";

  final String text;

  final List<AskResult> results;
  final AskMatch match;
}

enum AskError {
  offline('No connection. Check your internet and try again.'),
  failed("Couldn't answer that. Try again."),
  dailyLimit("That's all the questions for today. Try again tomorrow."),
  monthlyLimit("That's all the questions for this month."),
  accessOff('Ask is turned off for this account.'),
  signedOut('Your session ended. Sign in again.');

  const AskError(this.message);

  final String message;
}
