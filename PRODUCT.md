# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users
The owner and developer (Vinh) first, then a few family members (siblings). Each has their own account and private data; the owner creates the accounts. Everyone uses it on their own Android phone, both for fast entry during the day (a few seconds to log something) and for deeper review sessions (totals, trends, progress).

## Product Purpose
viOS is a personal "operating system" in the loose sense: the one hub for day-to-day life. Now: Finance (with Split for bill math) and Fitness. Later: email, contacts, and a vault for passwords and important info. Success: it is the one place each user reaches for to log and understand their own money and training, fast enough to log in seconds and clear enough to review without exporting anything.

## Positioning
Built for the owner and a few family members, not the public. No public sign-up, marketing or social features. Onboarding stays minimal, only what a new family member needs. Screens must not hard-code the owner's own data or defaults; preferences are per user.

## Operating Context
- Sideloaded release APK, shared directly with family; not on the Play Store.
- Email + password sign-in via Supabase Auth; sign-ups disabled. The owner creates each account in the Supabase dashboard.
- Settings holds each user's profile (nickname), which module opens first, the wallet payments switch, repeating entries, a replay of the intro, the app version and a link to the latest release. Nickname and first module belong to the account, so they follow the user to a new phone.
- Two usage modes of equal weight: quick logging on the go, and sit-down review.

## Capabilities and Constraints
- Flutter + Supabase (Postgres + Auth), Riverpod, go_router.
- Only the Supabase publishable key ships in the app.
- Schema changes live in `supabase/migrations/` as SQL.
- Every table has row-level security scoped to the signed-in user.
- Money is US dollars only for now. Wallet payments shown in another currency are skipped, not logged; per-user currency is future work.

## How Finance Decides
**First run**
- Only a new account with no data sees it: monthly take-home income (skippable), a budget, then a guided six-stop tour. Settings replays only the tour, not the income or budget steps.
- The starter budget is 50/30/20 (Bills, Expenses, Savings) or 70/20/10 (Bills 40 and Expenses 30, Savings 20, Debt 10), both editable, or the user sets their own.
- It makes one category per group, named after the group. No Rent or Groceries. Only dollar amounts are kept, so a later change of income rescales nothing.

**Repeating entries**
- Every month never logs by itself: it waits for a tap. A bill shows from 7 days before its due day until it's logged. Missed past months still show.
- A log in the current month is dated today. Editing the newest logged entry also changes next month's; editing an older one doesn't.
- Turning it off keeps past entries.

**Budget bills**
- A bill or debt payment with a due day is on Every month, so it shows as due with no entry logged first. It follows the same 7-day rule, in the current month only.
- Any entry in its category that month clears it, whatever the amount, so one paid for less than planned doesn't linger. A $0 one never shows.
- A category with repeating entries of its own is left to them, so nothing is listed twice.

**Wallet payments**
- Off by default, and each person turns it on on their own phone. Payments are added straight away with no confirm step, even while the app is closed. Offline ones, and ones for a month with no budget, wait up to 60 days.
- A place goes to the category it was last filed under. An unknown place is marked "Guessed" until the user files it.
- Signing out empties the waiting payments, so one person's never reach another's account.
- Entries also typed by hand aren't merged; the user deletes one.

**Without signal**
- A new entry is kept on the phone first and sent while viOS is open, never while it's closed. It's logged once, however many tries it takes, with the day and time it was saved.
- It counts on Home straight away. Until it's sent, it can be changed or deleted there. One the server refuses stays on the phone, marked, until the user fixes or deletes it.
- Waiting entries are filed by user and kept through sign-out, for that person's next sign-in only.
- The last loaded months are kept, so Home and New entry still open: this month and the latest other one. They stay through sign-out too, filed by user.
- Not covered: changing entries already sent, logging repeating entries, Budget and Split. Analytics and Ask see an entry once it's sent.

**Home and Analytics**
- Home leads with the expense category causing trouble, not the total.
- Spent on Analytics means Expenses, Bills and Debt, never Savings. Home's daily line counts Expenses only.
- This month is compared with the same days last month.
- Places on Analytics ranks by visits, not dollars, and needs at least two. Different spellings match by simple cleanup only, because a wrong merge would change a total.

**Ask**
- Off unless the owner adds a row to `ask_access` for that person; the default limits are 50 questions a day and 500 a month. Everyone gets the charts.
- Totals come from database queries, never from the model's own math, and answers show the entries behind them. A reply that finds no match shows none.
- It only reads, and only that user's rows. Questions and matching entries go to Anthropic; names from a split and receipt photos don't. Chats aren't saved.
- A group bill that wasn't logged can be found but never counts toward a total.

## Brand Commitments
- Name: viOS.
- Base: black "night" screens with paper-white text. There is no single app colour; each module has its own: Finance is cobalt #00216A, Fitness is red #D0453A. Login and the app icon are black. The full palette lives in `DESIGN.md`.

## Evidence on Hand
No real data yet. Do not invent balances, transactions or workout history in production screens. The one exception is the first-run tour: labelled sample data on the real Finance screens, kept in memory and gone when the tour ends.

## Product Principles
1. Logging is a few seconds or it won't happen: entry flows are short and thumb-reachable.
2. Review should explain itself: numbers come with the context needed to read them.
3. Few people, no ceremony: skip confirmations, onboarding and explanations a familiar user doesn't need.
4. Modules share one system, so gym and running feel like the same app as finance.
