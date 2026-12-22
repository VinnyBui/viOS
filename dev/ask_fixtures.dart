// Dev-only answers for the Ask screens: a normal one, close matches, a split
// that was never logged, and the worst case. Used by the dev harness and
// tests; never built into the APK.
import 'package:vi_os/features/finance/domain/ask.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';

const _eatOut = Category(
  id: 'eat',
  name: 'Eat Out',
  group: BudgetGroup.expenses,
  budgetCents: 0,
  icon: CategoryIcon.food,
);

AskEntry _entry(String id, int cents, int day, String? place) => AskEntry(
  transaction: Transaction(
    id: id,
    categoryId: _eatOut.id,
    amountCents: cents,
    date: DateTime(2026, 10, day),
    location: place,
  ),
  category: _eatOut,
);

final totalAnswer = AskAnswer(
  text: 'You spent \$77.50 on eating out from 1 to 24 October.',
  match: AskMatch.exact,
  results: [
    _entry('a1', 1800, 22, null),
    _entry('a2', 3100, 19, 'corner bistro #12'),
    _entry('a3', 2850, 5, 'Corner Bistro'),
  ],
);

final splitAnswer = AskAnswer(
  text:
      "You had grilled fish at Lake Grill on 6 October. You split this, but "
      "it isn't in your entries.",
  match: AskMatch.exact,
  results: [
    AskSplit(
      billId: 'bill',
      groupId: 'group',
      place: 'Lake Grill',
      date: DateTime(2026, 10, 6),
      myShareCents: 3200,
      billTotalCents: 9600,
      matchedItem: 'Grilled fish',
    ),
  ],
);

final closestAnswer = AskAnswer(
  text:
      "I couldn't find that in what you've logged. These are the closest "
      'matches.',
  match: AskMatch.closest,
  results: [_entry('c1', 2240, 8, 'Harbor Cafe')],
);

final uncheckedAnswer = AskAnswer(
  text: AskAnswer.unchecked,
  match: AskMatch.exact,
  results: totalAnswer.results,
);

final worstCaseAnswer = AskAnswer(
  text:
      'From 1 May to 24 October 2026 you spent \$1,234,567.89 at places whose '
          'names go on and on. ' *
      4,
  match: AskMatch.exact,
  results: [
    for (var i = 0; i < 40; i++)
      _entry(
        'w$i',
        123456789,
        1 + i % 24,
        'The Extraordinarily Long Named Neighbourhood Kitchen and Bar $i',
      ),
    AskSplit(
      billId: 'long',
      groupId: 'group',
      place: '',
      date: DateTime(2026, 10, 1),
      myShareCents: 99999999,
      billTotalCents: 999999999,
      matchedItem: 'Slow braised everything with a side of everything else',
    ),
  ],
);
