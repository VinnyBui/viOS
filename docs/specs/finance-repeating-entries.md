# Repeating entries

GitHub issue #16, "Repeating entries in Finance".

## Why
Rent, subscriptions and phone bills are the same entry every month. Today the user types each one again: amount, category, note. Logging should take seconds (PRODUCT.md principle 1), and here it can be one tap.

What exists today (from the code):
- **An entry is a row in `transactions`**: `category_id`, `amount_cents` (always positive; the category's group says in or out), `occurred_on` (a date), `note` (up to 200), `location` (up to 100), `created_at`, `wallet_key` (set only for wallet auto-adds) and `category_guessed`. RLS is `user_id = auth.uid()`, and `(category_id, user_id)` is a composite foreign key, so an entry can only point at its owner's category.
- **"Due" already means something on Home.** Bills, Savings and Debt categories have a monthly budget (and an optional due day on the Budget tab). When Home is filtered to one of those groups, every category that hasn't reached its budget shows as a `_DueRow` above Recent ("Not paid yet", "$X due"). Those rows can't be tapped. That is per category, not per entry: one "Subscriptions" bill category of $50 can't tell the user which subscription is still to log.
- **A month only shows categories in that month's plan** (`FinanceMonth.categories`). A month with no expense category shows "No budget yet" instead of Home.
- **Wallet auto-add** creates entries with `wallet_key` set. Entries a user types by hand have it null.
- **The first-run tour** uses `SampleFinanceRepository`, which builds a sample month in memory and ignores every write.
- **Finance settings** live in the app Settings screen (`/settings`), under Finance, next to the Wallet payments row. There is no separate finance settings route.

## What the owner wants to see
From the issue, in the owner's words:
- On an entry, a choice to mark it "every month".
- In each new month, the entry shows as due.
- One tap logs it for that month, with the same amount and category.
- Once it's logged for a month, it isn't due again that month.
- Turning "every month" off stops it showing as due. Past entries stay.
- Amounts follow the app's number style and are never cut off, even very long ones.
- There are clear messages when there are no repeating entries (empty) and when a save fails (error).
- Each user sees and logs only their own.

Logging waits for a tap (owner confirmed, 2026-12-21).

### How other apps do it
- **YNAB**: scheduled transactions sit in a collapsible "Scheduled" section at the top of the register. Nothing is entered on its own. When the date comes the user approves the entry, or enters it early. An edit can change one occurrence or all future ones. [support.ynab.com](https://support.ynab.com/en_us/scheduled-transactions-a-guide-BygrAIFA9)
- **Actual Budget**: posting is manual unless the user turns on "Automatically add". There are two post actions: on the scheduled date, or today. There's also "Skip scheduled date", and amounts can be approximate (±7.5%) for bills that vary. [actualbudget.org](https://actualbudget.org/docs/schedules)

The pattern: due items sit at the top of the list the user already reads, and one action logs each one. Both apps let the user skip a month or vary an amount. viOS v1 does neither: the user edits the logged entry afterwards (see open questions 4 and 5).

## Data

### New table `repeating_entries` (my call)
A repeat is its own row, not a flag on a transaction. A flag can't say which of twelve rent entries is "the" repeat, and it can't stop the repeat without touching past entries.

| column | type | notes |
|---|---|---|
| `id` | uuid pk | |
| `user_id` | uuid not null default `auth.uid()` | references `auth.users`, on delete cascade |
| `category_id` | uuid not null | composite FK `(category_id, user_id)` → `categories (id, user_id)`, as `transactions` does |
| `amount_cents` | bigint not null, `> 0` | what one tap logs |
| `note` | text not null default '', ≤ 200 | copied to each logged entry |
| `location` | text null, ≤ 100 | copied to each logged entry |
| `day_of_month` | smallint 1–31 | the day of the entry it was turned on from. Used for the "Due the 5th" label and to date a past-month log. Clamped to the month's last day (31 → 30 Nov) |
| `starts_month` | date, day = 1 | the month of the entry it was turned on from. That entry counts as the log for that month |
| `created_at` | timestamptz default now() | |

- `unique (id, user_id)`, so transactions can prove the link belongs to the same user.
- RLS: select, insert, update and delete only where `user_id = auth.uid()`, the same four policies as `transactions`. Nothing is shared between users.
- **Turning it off deletes the row** (my call). It's the simplest way to make it stop showing. Past entries keep their amount, category and date, and their link goes to null (below). Turning it on again later makes a new row.

### `transactions` gains `repeating_id` (my call)
- `repeating_id uuid null`, composite FK `(repeating_id, user_id)` → `repeating_entries (id, user_id)` **on delete set null** (only `repeating_id` is nulled). A repeat-logged entry is an ordinary entry: it can be edited, deleted and undone like any other.
- **At most one entry per repeat per month**, enforced in the database with a unique index on `(repeating_id, month of occurred_on)`. Two quick taps, or two phones signed in as the same user, can't log it twice. The engineer picks the exact form (for example a stored generated `occurred_month` column).
- `restoreTransaction` (Undo) writes `repeating_id` back so undoing a delete keeps the month logged.

### When a repeat is due (my call)
A repeat is **due in month M** when all of these hold:
- M is after `starts_month` and not after the current month. Future months never show anything.
- No entry with this `repeating_id` is dated in M.
- If M is the current month, today is on or after 7 days before the due day (`day_of_month`, clamped to the month). Never earlier than the 1st, so bills due on days 1 to 8 show from the 1st. Once showing, it stays until logged or the month ends (owner, 2026-12-21). Past months have no such wait.
- Its category is in M's plan. If the category was removed from the budget, the repeat hides for that month rather than logging into a category the month doesn't show.

Past months show their own missed repeats when the user goes back to them (see open question 3).

### Model and repository
- Domain: a `RepeatingEntry` model (id, categoryId, amountCents, note, location, dayOfMonth, startsMonth), and `Transaction` gains `repeatingId`.
- `FinanceMonth` gains `repeating` (the user's repeats) so it can work out `dueRepeats`. `loadMonth` loads the repeats alongside categories and transactions, and selects `repeating_id`.
- `FinanceRepository` gains:
  - `startRepeating(Transaction)`: creates the repeat from the entry and links the entry, in one RPC so it's all or nothing.
  - `stopRepeating(String repeatingId)`.
  - `logRepeat(RepeatingEntry, DateTime month)`: inserts the entry. A unique-index clash is treated as already logged, not as an error.
  - `loadRepeating()`: for the list screen.
- `SampleFinanceRepository` returns one sample repeat that's due this month: "Phone bill", Bills, $45.00, due the 5th. Writes stay ignored. The tour adds no step for it (my call).
- Test fake: `test/fake_*.dart` gains the same methods.

### Wallet entries
A repeat can be turned on from a wallet entry. The entries it logs are hand entries (`wallet_key` null, `category_guessed` false) (my call).

## Screens and flow

### Turning it on: the entry screen
- On the existing entry screen, the details card (Date, Location, Note) gets a fourth row: **Every month**, with a switch. It follows the same "changes save as you make them" rule as the rest of the screen (my call).
- On: calls `startRepeating`. The row's detail line reads "Due the 5th each month". If the entry is in a past month, the months after it up to now become due.
- Off: calls `stopRepeating` straight away, with no confirm (principle 3). A snackbar says "Stopped repeating. Past entries stay." with **Undo**. Undo makes a new repeat from the same entry (my call).
- Any entry linked to a repeat shows the switch on, not only the first one. Turning it off from any of them stops the repeat.
- **Changing the amount (my call).** Editing the amount, category, note or location of the newest entry linked to a repeat also updates the repeat, so next month logs the new values. Editing an older linked entry changes only that entry. This keeps the acceptance criterion "same amount and category" while letting a phone bill that went up carry forward (see open question 4).
- Error: the switch flips back. The existing error line under the card reads "Couldn't turn on Every month. Try again." or "Couldn't turn off Every month. Try again."

### Turning it on: new entry (my call)
The Details sheet on New entry (where/what) gets the same **Every month** switch under the two fields. The repeat starts from the saved entry. The first version could leave this out, as the issue only asks for it "on an entry". It's cheap, and it saves opening the entry again.

### Seeing what's due: Finance home
- **Where:** a "Due" block at the top of the list on Finance home, above the first day header. It shows under "All", under a group filter (only that group's repeats), and under a category filter (only that category's). It doesn't show under the "From wallet" filter (my call; see open question 2).
- **Each due row:** the outlined category tile (like `_DueRow`), the title (location, else note, else category name, matching how entry rows pick a title) and a meta line "Rent · Due the 1st". In a past month the meta reads "Not logged". On the right is the amount in `titleMedium` tabular digits, and a **Log** button (48dp target). The amount never truncates; it scales down within its share of the row, as `_DueRow` does, so a $99,999.99 amount and a long title both fit at 320dp and 200% text. The designer decides whether the whole row or only the button logs.
- **Order:** by due day, then title.
- **Overlap with the category due rows** (Bills, Savings, Debt filters): repeat rows come first. The category's own due row below them stays and keeps showing what's left of the category budget. The repeat isn't counted twice: once it's logged, the category row already counts that money as paid (my call).
- **Income repeats** (for example a paycheck) are allowed. Their meta reads "Expected the 25th" (my call).
- With nothing due, the block isn't there. Home doesn't get its own empty message for this.

### One tap: logging
- **Log** inserts an entry with the repeat's category, amount, note and location, linked by `repeating_id`.
  - In the current month it's dated **today** (my call; see open question 5).
  - In a past month it's dated the repeat's day, clamped to that month.
- The row leaves the Due block, and the new entry appears in its day group with the usual row animation. Under reduced motion it fades and doesn't move.
- A snackbar reads "Logged $1,450.00 · Rent" with **Undo** (deletes it, so it's due again), in the same style as the "Saved …" snackbar on New entry.
- Error: the row stays due and a snackbar reads "Couldn't log Rent. Try again." or the repository's offline message. Server text is never shown.

### Managing them: Repeating entries screen
- The Finance section of app Settings gets a row under Wallet payments: **Repeating entries**, with a count ("3") or "None". It opens `/finance/repeating`, a night screen with no cobalt.
- Title "Repeating entries". The list shows each repeat: category tile, title, "Rent · Due the 1st", and the amount (tabular, never cut off). It's sorted by due day.
- Tapping a row opens the newest entry linked to it in the entry screen, where the switch and edits live. No second editor (my call).
- Swiping a row stops the repeat, with the same Undo snackbar as the entry screen.
- A repeat whose category isn't in this month's budget shows "Category not in this month's budget" in muted text.
- **Empty state:** "No repeating entries yet" (title) and "Open an entry and turn on Every month. It will show as due a week before its day each month."
- **Load error:** "Couldn't load your repeating entries." with **Try again**.

### Not shown
- A month with no budget shows "No budget yet" as today, so no Due block.
- Months after the current one show nothing due.

## Out of scope
- Logging automatically without a tap (the owner chose to wait for a tap).
- Weekly, yearly or custom schedules. Every N months.
- Reminders or notifications.
- Skipping a month without logging (see open question 3).
- Matching a wallet auto-add to a due repeat. If both happen, the user deletes one.
- Making the existing category due rows (Bills, Savings, Debt) tappable to log.
- Split and Fitness.
- Anything shared between users.

## Decisions
Owner, 2026-12-21:
- Logging waits for a tap.
- Home shows due repeats as mock **B**: a summary card under the headline ("3 due") that opens a sheet with a Log button per bill. This replaces the "Due block at the top of the list" described under "Seeing what's due"; the row content, order and error rules there apply to the sheet.
- A bill shows from 7 days before its due day until it's logged.

Told to the owner as defaults, no objection so far:
- A missed past month shows its repeats as "Not logged". No "Skip this month".
- Editing the newest linked entry updates the repeat.
- A one-tap log in the current month is dated today.

My call: the Every month switch is on both the entry screen and New entry.

## Implementation plan
Where this differs from the sections above, this wins.

**Changes from the draft (my calls)**
- Stopping sets `stopped_at` instead of deleting the row. Links stay, so Undo is exact and later months already logged don't turn due again.
- The Home card ignores Home's filter: it sits above the filter row and counts the whole month.
- No `loadRepeating()`: `FinanceMonth.repeating` already has every active repeat.
- The tour sample has no repeats, so the tour doesn't change.
- Repeat title: location, else note, else category name, else "No category".
- Income: the card reads "3 due · 1 expected" and its total counts money going out only. With income only it reads "1 expected" and totals the income. A past month reads "4 not logged" (all of them), same total rule.
- Route is `/settings/repeating` (child of settings, root navigator, always the night theme).

### Part 1: data (backend-engineer)
Files: a new `supabase/migrations/<timestamp>_finance_repeating_entries.sql`; `lib/features/finance/domain/{repeating_entry.dart (new), finance_month.dart, finance_repository.dart}`; `lib/features/finance/data/{supabase,sample}_finance_repository.dart`; `dev/finance_fixtures.dart` (`FixtureFinanceRepository`); tests `finance_month_test.dart`, `supabase_finance_repository_test.dart`, `sample_finance_repository_test.dart`.

Migration:
- `repeating_entries` as in the Data table above plus `stopped_at timestamptz` null. `unique (id, user_id)`, index on `user_id`, category FK `on delete restrict`, RLS and grants copied from `transactions` (revoke anon, four own-row policies).
- `transactions.repeating_id uuid` with FK `(repeating_id, user_id)` → `repeating_entries (id, user_id) on delete set null (repeating_id)`.
- Unique index on `(repeating_id, date_trunc('month', occurred_on::timestamp))` where `repeating_id is not null`.
- `start_repeating(p_transaction_id uuid) returns uuid`. Lock the transaction row (`for update`); raise if not found. If it's linked to an active repeat, return that id. If linked to a stopped one, clear `stopped_at`, copy category, amount, note, location and day from this entry, and set `starts_month` to the month of the newest linked entry. Otherwise insert a repeat from the entry and link it.
- `add_repeating_transaction(p_category_id, p_amount_cents, p_occurred_on, p_note, p_location) returns uuid`: insert the transaction, then call `start_repeating`. One transaction, so a retry can't duplicate.
- After-update trigger on `transactions`: when `repeating_id` is set and unchanged, category, amount, note or location changed, and no other entry with the same `repeating_id` has a later `occurred_on`, copy those four onto the repeat.
- All functions `security invoker`, `set search_path = ''`, execute revoked from public and anon and granted to authenticated, like `save_plan`.

Domain:
- `RepeatingEntry(id, categoryId, amountCents, note, location, dayOfMonth, startsMonth)` with `int dueDay(DateTime month)` (clamped to the month's length).
- `Transaction.repeatingId` (nullable; kept by `copyWith`, which takes `String? Function()? repeatingId`).
- `FinanceMonth.repeating` (`List<RepeatingEntry>`, default `const []`, active only; kept by `without`).
- `FinanceMonth.repeatTitle(RepeatingEntry)` (title rule above).
- `FinanceMonth.dueRepeats(DateTime today)`: empty for a future month; skip when `month` isn't after `startsMonth`, when the category isn't in the plan, or when a transaction has that `repeatingId`; in the current month also skip while `today.day < dueDay - 7`. Sorted by due day, then title.

Repository:
- `addTransaction` gains `bool everyMonth = false` (true calls the add RPC).
- `Future<String> startRepeating(String transactionId)`: "Couldn't turn on Every month. Try again."
- `Future<void> stopRepeating(String repeatingId)`: "Couldn't turn off Every month. Try again."
- `Future<void> resumeRepeating(String repeatingId)`: Undo of stop, only clears `stopped_at`.
- `Future<Transaction?> logRepeat(RepeatingEntry repeat, DateTime date, {required String title})`: inserts and returns the entry; null when the unique index says it's already logged (23505). Failure: "Couldn't log <title>. Try again."
- `Future<Transaction?> newestRepeatLog(String repeatingId)`: newest `occurred_on`, or null.
- `loadMonth` also reads active `repeating_entries` and selects `repeating_id`. `restoreTransaction` writes `repeating_id`; `updateTransaction` never sends it. An update that hits 23505 says "This repeating entry is already logged in that month."
- Sample repository: no repeats, writes ignored. Fixture repository: real in-memory behaviour, including the newest-entry rule.

### Part 2: Home (flutter-engineer A)
Files: `finance_home_screen.dart`, new `presentation/due_sheet.dart`, `finance_home_screen_test.dart`, new `due_sheet_test.dart`.
- **Card**, in `_MonthBody` between the headline block and the 20px gap above `_SpendLine`, inside the settle animation (`_Rise`). Only when `dueRepeats(today)` isn't empty. Margin 16 top, 24 sides. `PressIn`, padding 12/16, radius 14, `NightColors.card`, gap 12. Tile 40, radius 12, `NightColors.rule`, 20px `ink` `Icons.repeat`. Label `titleMedium` `ink`; total below in `bodyMedium` `inkSoft`, scaled down, never cut. Chevron 20 `inkSoft`.
- **Sheet**: modal, `NightColors.card`, drag handle, scrollable, padding 24 sides and bottom. Title `headlineSmall`: "Due in January" or "Not logged in December". List 8 below. Watches `financeMonthProvider(month)`.
- **Row**: 12 vertical, gap 12, top-aligned, 1px `NightColors.rule` between. Outlined `IconTile` 40 in the category's colour. Title `bodyLarge`, wraps. Meta `bodySmall` `inkSoft`: "Housing · Due the 1st", "Housing · Expected the 25th" (income), "Housing · Not logged" (past). Right: amount `titleMedium` tabular, scaled down; below it a "Log" button, 48 target, 36 visual, padding 20, radius 14, `NightColors.rule` fill, `labelLarge` `ink`, screen reader label "Log <title>, <amount>".
- **Log**: that row's button is off while saving. Date: today in the current month, else the repeat's clamped day. On success invalidate `financeMonthProvider` (whole family) and show "Logged $1,450.00 · Rent" with Undo (`deleteTransaction`, invalidate). Null result: just refresh. Failure: the row stays and the message shows.
- **Snackbars** show above the sheet: give the sheet its own `ScaffoldMessenger`/`Scaffold` and keep room so the snackbar never covers a Log button. When the last one is logged, close the sheet and show the snackbar with Undo on Home. `Motion.undo`, `persist` under accessible navigation, as in `_delete`.
- Rows leave with a fade and size change using `Motion` tokens; fade only under reduced motion.

### Part 3: entry, new entry, settings, list (flutter-engineer B)
Files: `entry_screen.dart`, `add_transaction_screen.dart`, new `presentation/repeating_screen.dart`, new `presentation/every_month_row.dart` (shared row), `app_router.dart`, `settings_screen.dart`, and their tests (new `repeating_screen_test.dart`).
- **Every month row**: whole row toggles, one merged switch semantics node. Entry card version: fourth row of `_DetailsCard`, min height 56, padding 0/16, gap 12, 20px `inkSoft` `Icons.repeat`, label `bodyMedium` (`inkSoft` off, `ink` on); when on, "Due the 5th each month" in `bodySmall` `inkSoft`. Reuse the Settings switch look (teal on). New entry version, under the two fields of `DetailsSheet`: min height 56, padding 8/12/0, icon 24, label `bodyLarge`, "Done" 12 below.
- **Entry screen**: on when the entry's `repeatingId` is among the loaded month's `repeating`. Keep the id in its own state field so an amount save in flight can't drop it, and include it in the entry the trash pops with. Flips at once, flips back on failure with the message in the existing error line. Off shows "Stopped repeating. Past entries stay." with Undo (`resumeRepeating`). Invalidate the whole `financeMonthProvider` family after a toggle, and after any save on a linked entry.
- **New entry**: `everyMonth` goes to `addTransaction`, counts toward the Details chip's `filled`, and is cleared by "add another". On also invalidate the whole family.
- **Settings**: the Finance section always shows; the wallet rows keep their `access != null` condition. New row under them: `Icons.repeat`, "Repeating entries", count or "None" in `bodyMedium` `inkSoft` (nothing until loaded), chevron.
- **List screen**: back arrow as in Settings; "Repeating entries" `headlineLarge`, padding 8/24/16. Data from `financeMonthProvider(thisMonth)`. Rows sorted by day: 12 vertical, 24 sides, 1px `NightColors.rule` under each, filled `IconTile` 40, title `bodyLarge`, meta `bodySmall` "Housing · Due the 1st", amount `titleMedium` never cut. Category not in the plan: "Category not in this month's budget" in `inkMuted`. Tap opens `newestRepeatLog` in the entry screen (no entry left: say "Nothing logged for this one yet."). If the entry screen pops with an entry, delete it with the same Undo snackbar as Home. Swipe left stops it, reusing `DeleteTile` and Home's `Dismissible` behaviour, with a screen reader "Stop repeating" action and the Undo snackbar.
- States: skeleton (`core/widgets/skeleton.dart`); empty (padding 40/24): "No repeating entries yet" `titleLarge`, 12 below in `bodyLarge` `inkSoft` "Open an entry and turn on Every month. It will show as due a week before its day each month."; error: "Couldn't load your repeating entries." `bodyLarge`, 20 below an outlined "Try again".
- Test with the real app router that opening the list from Settings, then an entry from the list, then Back twice returns to Settings.

### Part 4: App Map renders
Add to `dev/screens_test.dart`: Home with the due card, the sheet, the sheet after a Log, the entry with the switch on, the Repeating entries screen, and its empty state.
