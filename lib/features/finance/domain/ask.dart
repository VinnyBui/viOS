library;

import 'finance_month.dart';

const maxQuestion = 500;

/// How many earlier questions and answers go along with a new one.
const askHistory = 3;

/// Whether this user has Ask. Without it the box isn't shown; the server
/// checks again on every question.
class AskAccess {
  const AskAccess({required this.enabled});

  static const off = AskAccess(enabled: false);

  final bool enabled;
}

/// An earlier question and its answer, so "and last month?" works.
class AskExchange {
  const AskExchange({required this.question, required this.answer});

  final String question;
  final String answer;
}

/// How well what's listed matches the question.
enum AskMatch {
  /// What the answer rests on.
  exact,

  /// Nothing matched well: offer these as "Closest matches".
  closest,

  none,
}

sealed class AskResult {
  const AskResult();
}

/// A logged entry; it opens the Entry screen.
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

  /// Empty when the bill has none.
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

  /// What to show when the answer's amounts couldn't be checked.
  static const unchecked = "Here's what I found";

  /// Plain text. Never markdown or links.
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
