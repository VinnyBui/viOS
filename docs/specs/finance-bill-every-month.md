# Every month on Budget bills

## Why
The owner set up a bill with an amount and a due day in Budget and expected it on Home when due. Nothing showed: Every month lives only on a logged entry, and a bill's due day is just a label. In the owner's words: "How come when i create a new bill item, I don't see a repeat option until I logged in one".

## What the owner wants
- An Every month switch on the bill itself, in the Budget category sheet, when adding or editing one.
- With it on, the bill shows as due on Home with no entry logged first.

## Evidence
- Goal: "Every due bill is logged within 7 days of its day" (`project-goals`). It can't move while bills never become due.
- Exists already: Home's due card and the due sheet with a Log button (`_DueCard`, `due_sheet.dart`), and `due_day` on `category_budgets`. Only the link between them is missing.
- Other apps (Mobbin: Rocket Money "Add bill", Cleo "Bill details", Ubank, Zopa "Schedule this payment", Monzo) put the schedule on the bill form beside the amount. Zopa and Monzo use a switch that reveals the day.

## Behaviour
- Covers Bills and Debt, the two groups with a due day.
- A bill is due in the current month from 7 days before its day (clamped to the month's last day) until it's logged, in the same card and sheet as repeating entries, sorted together by day.
- Any entry in that category this month clears it, whether from Log, typed by hand or from the wallet. A bill paid for less than planned doesn't linger.
- Log adds an entry for the planned amount, dated today, in that category with no note. Undo removes it. Tapping twice logs once.
- A category that has its own repeating entries is left to them, so nothing is listed twice.
- A $0 bill never shows. Bills show only in the current month; past months keep today's "Not paid" rows under the Bills filter.
- Changes follow Budget's rule: nothing applies until the budget is saved.

## Options to mock
- **A. Switch under Due day.** Due day stays as it is; Every month is a separate row below it. On needs a day.
- **B. Switch reveals the day.** Every month replaces the bare Due day field. On shows the day field under it; off means no day. Bills that already have a day are on.
- **C. Switch in the bills list.** The sheet is unchanged; each row in the Bills list carries the switch, so several can be set in one pass.

## Out of scope
Reminders, other schedules, automatic logging, Savings and Income, changing Every month on entries.

## Decisions
Owner, Jan 1, 2027: **B**, the switch reveals the day. Mocks: page "Bills every month" on the mockups canvas.

My calls:
- `due_day` set means Every month is on, so there is no database change.
- In the due sheet a bill's second line reads "Bills · Due the 1st" (or "Debt · ..."), since its title is already the category name.
- Logging a bill goes through `addTransaction`, so unlike a repeating entry it also works without signal.

## Implementation plan
No migration, no new repository method. Comment only where the why isn't obvious.

### Domain: `lib/features/finance/domain/finance_month.dart`, new `due_item.dart`
- `Category` gains `int? dueDay` (optional, default null).
- `due_item.dart`: `DueItem { String id; String categoryId; int amountCents; int day; String title; RepeatingEntry? repeat; }`. `repeat` is null for a Budget bill. `id` is the repeat's id, or `bill:<categoryId>`. `day` is already clamped to the month. Export it from `finance_month.dart` like `repeating_entry.dart`.
- Share one clamp helper between `RepeatingEntry.dueDay` and bills.
- `FinanceMonth.dueItems(DateTime today)`: `dueRepeats(today)` mapped to items, plus the due bills, sorted by day then title (lower case). `dueRepeats` keeps its behaviour and tests.
- A bill is due when: `month` is today's month; its group is bills or debt; `dueDay` is set; `budgetCents > 0`; `today.day >= day - 7`; no transaction this month has its `categoryId`; no active repeat in `repeating` has its `categoryId`. Amount is `budgetCents`, title is the category name.

### Data
- `supabase_finance_repository.dart` `loadMonth`: select `due_day` too and pass it to `_category`.
- `waiting_entry.dart` `_categoryToJson` / `_category`: key `'due'`, missing reads as null (months kept by older versions have none).
- `sample_finance_repository.dart`: leave `dueDay` out of its months, so the tour doesn't change.

### Home: `finance_home_screen.dart`, `due_sheet.dart`
- `_DueCard` and the sheet take `DueItem`s from `dueItems(today)`. Repeats look and behave exactly as now.
- Row second line: a bill reads "<group name> · Due the 8th" (Bills, Debt); a repeat keeps "<category name> · ...".
- Log on a bill: `addTransaction(id, categoryId, amountCents, date: today, savedAt: now)`. Make the id with `newId()` once per item and keep it in the sheet's state, so trying again after a failure can't add two; drop it after Undo. Build the `Transaction` with that id for the "Logged ..." message and Undo (`deleteTransaction`). Failure message as for repeats.

### Budget: `budget_screen.dart` `_CategorySheet`
- A past month keeps the plain Due day field with no switch, as before, since its edits stay in that month.
- Bills and Debt only. Order: Name, `EveryMonthRow.sheet`, then the Due day field only while the switch is on.
- Starts on when the category has a `dueDay`, off for a new one.
- Turning it on shows the field and puts the cursor in it. Turning it off hides it and clears its error; the typed day comes back if it's turned on again before saving.
- The field opens with `AnimatedSize` using `Motion.medium` and `Motion.easeOut`; no movement under reduced motion.
- On with an empty or wrong day: "Pick a day from 1 to 31." under the field. Off saves `dueDay` null.
- Name's keyboard action: next while on, done (and submit) while off.

### Tests
- `finance_month_test.dart`: due window (8 days before no, 7 yes), clamped day, cleared by any entry, hidden at $0, hidden when the category has a repeat, not in past or future months, Debt included, Expenses not, sort with repeats.
- `supabase_finance_repository_test.dart`: `due_day` read into the month. `waiting_entries_test.dart`: kept and read back; an old copy without the key loads.
- `due_sheet_test.dart`: logging a bill, its Undo, a retry after failure reuses the id, a double tap adds one.
- `budget_screen_test.dart`: update the existing Due day tests; add on/off, empty day error, existing bill starts on, off saves null.
- `dev/finance_fixtures.dart` and `dev/screens_test.dart`: months carry `dueDay`; render the sheet with the switch off and on. Keep the existing renders meaningful.
