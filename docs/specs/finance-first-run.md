# First run: income, starter budget, tour

## Why
The owner hands viOS to family members who have never seen it. Today a new account opens on Finance Home with "No budget yet" and a "Set up budget" button. That drops them on an empty Budget tab with five groups and no guidance, and the rest of the app (logging, Split, Fitness, Settings) is left for them to find on their own. Nothing writes example data, so they never see what a working month looks like.

## Users
- A new family member signed in for the first time, on their own phone and account. They have no categories, budgets or entries, and may never have used a budget app.
- Existing users (the owner, anyone already set up) should not see it (my call; see open question 5).
- Every account is separate. Nothing here is shared between users, and nothing uses the owner's names, amounts or defaults.

## What the owner wants to see
(Paraphrased from a voice call.)
- An introduction that uses the real app screens, or a believable fake of them. Not text slides.
- It shows the screens they'll use every day.
- The first question is their monthly income.
- From that, they either set their own budget or take a starter budget.
- The starter budget does **not** create subcategories like Rent or Groceries. It splits income by percentage across the existing groups (savings, bills, expenses, debt). They can tweak the percentages, or skip and set their own.
- Two tour styles to compare: (A) coach marks on the real screens, (B) demo mode with sample data they can explore, then clear.

### How other apps do it
- **Rocket Money, Copilot and Monarch** don't use percentages. They build the first budget from linked-bank history: income from paychecks, then bills, then a suggested amount per category, each one adjustable ([Rocket Money](https://help.rocketmoney.com/en/articles/2649810-creating-a-budget), [Copilot](https://help.copilot.money/en/articles/11157550-quick-start-guide), [Monarch flex](https://www.monarch.com/flex-budgeting-simplify-your-spending-with-just-one-number)). viOS has no bank link or history, so a percentage split is the right stand-in. Rocket Money's shape still works: income first, one screen, then adjust.
- **Monarch "Flex"** budgets at the group level: fixed, flexible and non-monthly, plus one flex number. That's close to what the owner wants for the starter budget.
- **YNAB** (mobile) uses a setup checklist the user can leave and come back to ([YNAB](https://www.ynab.com/whats-new/set-up-ynab-at-your-own-pace)). There's no sample data.
- **NN/g**: swipe-through tutorials didn't make users more successful, and readers rated tasks harder. Help inside the real UI works better ([NN/g](https://www.nngroup.com/articles/mobile-tutorials/)). This supports the owner's "real screens, not slides".

## What exists today (from the code)
- **Amounts live on categories, never on groups.** `categories` has a `group`. `category_budgets` holds `amount_cents` per category per `effective_month`, and carries forward to later months. A group's total is the sum of its categories (`BudgetPlan.groupCents`). **A group can't hold an amount unless it has a category row.**
- **Income is the same.** Planned income is the `amount_cents` of categories in the `income` group (`BudgetPlan.incomeCents`). Money actually received is logged as transactions against an income category.
- **Home needs an expense category.** `FinanceMonth.hasBudget` is `expenses.isNotEmpty`; otherwise Home shows "No budget yet". New entry needs at least one category ("Set up a budget to log entries."). Wallet auto-add files unknown places under the misc expense, else the first expense.
- **Saving uses `save_plan(p_month, p_items)`**, all or nothing. A new category is an item with `id: null`, and the budget applies from that month on.
- **Per-user settings** (`display_name`, `home_module`) are in Supabase Auth `user_metadata` via `SupabaseAuthRepository._updateMetadata`.
- **Screens used every day:**
  - Finance Home: Left to spend, spend line, category and group cards, Recent, and the + button. Double-tap opens an entry, swipe deletes it.
  - New entry: amount, keypad and category.
  - Budget: donut and group rows; tap a group to edit it.
  - Split: Open/Settled, the + button with Scan / Choose a photo / Type it in, and groups.
  - Fitness: Activities, Record, logging a workout, and Progress.
  - The module sidebar (swipe from the left) and Settings (nickname, Open on, Wallet payments).

## The flow
1. **Income.** First screen after the first sign-in: "What comes in each month?" One amount field for a typical month's take-home pay, in the app's currency, which is USD for now. One primary action: Next. "Skip for now" is a text button under it, and skipping goes to step 3b.
2. **Choose.** Two options:
   - "Start with a suggested split" (primary)
   - "I'll set my own budget" (text button)
3. **a. Starter budget.** One screen showing the income at the top, then one row each for Bills, Expenses, Savings and Debt. Each row has:
   - its group colour key (as on Budget)
   - the percentage, with − and + in 5% steps; tapping the number lets you type one
   - the dollar amount it comes to
   A line under the rows reads "Left to assign $X", or "Over-planned" in seal red, the same as the Budget overview. "Use this budget" saves it and is allowed even when the total isn't 100%, as on Budget (my call). Back returns to the choice.
   **b. Own budget.** Saves the income as an Income category, if one was entered, and goes on to the tour. The tour ends on the Budget tab with a coach mark on the Income/Expenses rows: "Add what you spend on here." (my call)
4. **Tour.** See the tour options below. It's skippable from every stop. It ends on the user's real Finance Home with their starter budget, so Home shows a real "Left to spend".
5. **Done.** The first-run flag is set and the flow never shows again. It can be replayed from Settings (open question 6).

If the app closes mid-flow, nothing is saved before "Use this budget", so the next launch starts again at Income. If the budget was saved but the tour wasn't finished, the next launch resumes at the tour (see Data).

## Starter budget proposal
50/30/20 maps "needs" to fixed bills **and** to part of day-to-day spending such as groceries and transport. In viOS those day-to-day costs are **Expenses**, so "needs" splits across two groups.

| Group | Default | Why |
|---|---|---|
| Bills | 40% | Most of "needs": rent, utilities, phone, insurance |
| Expenses | 40% | The 30% "wants" plus about 10% of "needs" (food, transport) |
| Savings | 20% | The "20" of 50/30/20 |
| Debt | 0% | Many new users have none. Raising it takes from Savings first (my call) |

(my call; alternatives in open question 2)

- Amounts are worked out in cents and rounded down per group. Any leftover cents go to Expenses, so the plan adds up to the income exactly (my call).
- **One category per group, named after the group** ("Bills", "Expenses", "Savings", "Debt", and "Income"), each with its group's default icon. Expenses uses `misc`. These aren't subcategories in the owner's sense: each one *is* the group's budget, because a group can only hold an amount through a category. Later the user can rename one or split it into real categories on the Budget tab. (my call; open question 3)
- A group at 0% gets no category, so Debt is skipped by default. **Expenses is always created**, even at 0%, so Home and New entry work. (my call)
- Percentages aren't stored, only the dollar amounts. Changing income later doesn't rescale anything. (my call)

## Tour options
**A. Coach marks on the real screens.** A highlight ring and a one-line caption step through the user's own screens: Home → + → Budget → Split → the sidebar → Settings.
- Good: it's the real app, with nothing fake to clear. Budget looks real, since the starter budget fills the donut.
- Bad: Home has no entries yet, so the spend line, the cards' bars, Recent, double-tap and swipe all show empty. The tour would point at blank space, which is the thing the owner doesn't want. Split and Fitness are empty too.

**B. Demo mode with sample data.** The same screens, filled with a believable month: the user's own starter budget plus about 10 sample entries (Corner Bistro, Bus pass, Paycheck…), one open Split group (Anna, Ben) and two past workouts. A persistent "Sample data · End tour" bar sits on top. The user can explore freely, and "End tour" clears it all.
- Good: every daily screen looks the way it will in a few weeks.
- Bad:
  - It's free-form, so a new user may not find the key moves.
  - PRODUCT.md says "do not invent balances, transactions or workout history in production screens", so this needs the owner's OK and a clear label.
  - Several things write data on their own and must be turned off in demo:
    - wallet auto-add, which would import into the fake month or, worse, the real one
    - the receipt scan, which calls the paid edge function
    - the open workout, which is saved on the phone
    - the budget save

**Recommendation: B with a short guided path** (my call). Sample data on the real screens, with 5–6 coach marks the user can tap through or skip to "Explore on your own":
1. Left to spend and the spend line
2. The + button: log in seconds
3. A Recent row: double-tap to open, swipe to delete
4. The Budget tab
5. The sidebar: Fitness lives here
6. Settings: nickname and Open on

"End tour" lands on their real Home. This answers the owner's point (real screens with something on them) without free exploration leaving them lost.

**Data safety for demo (my call):**
- Demo runs inside a nested `ProviderScope` that overrides the Finance, Split and Fitness repositories with in-memory ones, seeded from a sample fixture that ships in `lib/`. `dev/` isn't shipped.
- No demo row is ever sent to Supabase. Ending the tour throws the scope away.
- In demo: `WalletSync` is off, and Scan / Choose a photo show "Not in the tour". Starting a workout is either kept in memory or blocked (implementation choice).

## Data
- **No new table and no migration.** The starter budget is one `save_plan` call for the current month, with an item per created category. RLS is unchanged (`user_id = auth.uid()`). (my call)
- **First-run state** goes in `user_metadata` as `first_run`. It's absent on a new account, then `budget_done` once the budget step is saved or skipped, then `done` after the tour. It's per account, so it follows the user to a new phone. It's never used in RLS or for any permission. (my call)
- **Who sees it:** a signed-in user whose `first_run` is absent **and** whose `firstDataMonth()` is null. If `first_run` is absent but they already have data (existing users), the app quietly sets `done`. (my call)
- If saving the flag fails (offline), the flow still finishes. The flag is retried on the next launch, and it can't show the flow again because `firstDataMonth()` is no longer null. (my call)
- **Demo data** lives only in memory and is never stored.

## Out of scope
- Template subcategories (Rent, Groceries…), and suggestions based on spending history or a bank link.
- Per-user currency. The field uses USD, as the rest of Finance does.
- Fitness setup (units, first workout) and Split group setup.
- A setup checklist, reminders or notifications.
- Asking for a nickname in this flow (Settings has it; open question 8).
- Updating PRODUCT.md ("Onboarding stays minimal", "no invented data"). The PM does that once the owner decides.

## Open questions for owner
1. **Tour style?** A (coach marks on their real, mostly empty screens), B (sample data to explore, then clear), or B with a 5–6 stop guided path (my pick). B means showing labelled sample data despite the "no invented data" rule. OK?
2. **Starter split?** Bills 40 / Expenses 40 / Savings 20 / Debt 0 (my pick), classic Bills 50 / Expenses 30 / Savings 20, or ask "Do you pay off debt?" and use 40 / 35 / 15 / 10.
3. **One category per group named after the group (Bills, Expenses, Savings, Debt)?** Yes (my pick; needs no schema change). The alternative is group-level budgets, which needs a new table and Home rework.
4. **Which screens are in the tour?** Finance (Home, New entry, Budget) plus one stop each for the sidebar and Settings (my pick), or Split and Fitness stops too.
5. **Existing users:** never shown (my pick), or shown once after the update?
6. **Replay:** a "Replay intro" row in Settings (my pick), or no replay?
7. **Income:** monthly take-home, skippable (my pick), or required?
8. **Ask for a nickname in first run?** No, it stays in Settings (my pick), or yes, as step 0.

## Owner decision: starter splits (Dec 17)
Offer two splits to pick from, both editable before saving:
- **50/30/20:** Bills 50%, Expenses 30%, Savings 20%, Debt 0%.
- **70/20/10:** Bills 40% + Expenses 30% (the 70), Savings 20%, Debt 10%.

## Settled (Dec 17)
- Tour: **B, sample data with a 6-stop guided path** (Vinny picked it; this is the OK for labelled sample data in the tour only).
- Splits: 50/30/20 and 70/20/10, as above. One category per group, named after the group.
- The rest take the researcher's picks: stops are Finance Home, New entry, a Recent row, Budget, sidebar, Settings; existing users never see it; "Replay intro" row in Settings; income is take-home and skippable; no nickname step.
- The tour is **guided only**: taps on the app behind it are blocked, only Next / Back / End tour work. This means nothing can write data during the tour, so no per-feature demo switches are needed beyond pausing wallet sync.

## Implementation plan
Approved artboards: canvas row "First run" (`project/FirstRunStart.dc.html`, `project/FirstRunTourB.dc.html` in https://claude.ai/artifact/TB3WtE3p3zSQwAmKWx3EAi). Read values from that source and map them to `AppTheme`/`NightColors`/`ChartColors`, `TextTheme` roles and `Motion` tokens. No raw hex.

### 1. Data (backend-engineer)
- `lib/features/auth/domain/auth_repository.dart`: add `enum FirstRun { pending, budgetDone, done }` (stored by name, absent → `pending`), `FirstRun get firstRun;` and `Future<void> setFirstRun(FirstRun step);` (throws `AuthFailure(saveFailedMessage)`).
- `lib/features/auth/data/supabase_auth_repository.dart`: key `first_run`, via the existing `_updateMetadata`. Add `firstRunProvider` next to `homeModuleProvider`, same pattern (`_onSignInOrOut`).
- `test/fake_auth_repository.dart`: in-memory `firstRun`, default `FirstRun.done` so existing tests are unaffected.
- `lib/features/finance/domain/starter_budget.dart` (new, pure):
  - `enum StarterSplit { fiftyThirtyTwenty, seventyTwentyTen }` with percents per out-group: 50/30/20/0 and Bills 40 / Expenses 30 / Savings 20 / Debt 10.
  - `Map<BudgetGroup,int> splitCents(int incomeCents, Map<BudgetGroup,int> percents)`: floor per group, leftover cents to Expenses.
  - `List<PlanEdit> starterEdits(int incomeCents, Map<BudgetGroup,int> cents)`: new `PlanCategory`s (id null) named "Income", "Bills", "Expenses", "Savings", "Debt" with icons `pay`, `bill`, `misc`, `savings`, and the debt icon used today in `category_style.dart`. Skip a group at 0 except Expenses (always created). Skip Income when income is 0. `sortOrder` 1, `detailsChanged`/`budgetChanged` true.
  - Unit tests in `test/features/finance/starter_budget_test.dart`: both splits on $4,200.00, odd cents ($12,480.51), 0 income, a group at 0, totals equal income exactly.
- `lib/features/finance/data/sample_finance_repository.dart` (new, ships in `lib/`): `SampleFinanceRepository implements FinanceRepository`, in memory only, never touches Supabase. Built from the user's starter amounts (or a $4,200 50/30/20 default if they skipped), this month, ~10 entries as in the Tour B artboard. Writes are no-ops. Test: it never needs a Supabase client.

### 2. Screens (flutter-engineer)
- `lib/features/onboarding/presentation/income_screen.dart`: "What comes in each month?", reuse `amount_input.dart` for the field, Next (primary, paper white), "Skip for now".
- `lib/features/onboarding/presentation/split_choice_screen.dart`: two selectable split cards with the stacked bar and key (group colours from `category_style.dart`/`ChartColors`), "Use this split" primary, "I'll set my own" text button.
- `lib/features/onboarding/presentation/starter_budget_screen.dart`: income at top, one row per out-group with colour key, amount, −/+ (48dp, 5% steps, tap the number to type), "Left to assign" / "Over-planned" (seal red) line. "Use this budget" calls `financeRepositoryProvider.savePlan(thisMonth, starterEdits(...))`; disabled with the artboard's hint while over 100%. "Skip" saves only the Income category. On save failure show the snackbar copy used by Budget.
- "I'll set my own" and "Skip for now": save Income only (if any), set `budgetDone`, go to the tour.
- `lib/features/onboarding/presentation/tour.dart`: `TourScope` = a nested `ProviderScope` overriding `financeRepositoryProvider` with `SampleFinanceRepository` and a `tourActiveProvider` = true, wrapping the real `FinanceShell` routes. An overlay on top: the "Sample data · End tour" strip, a dimmed scrim with a rounded spotlight cut-out around the target, a caption card with step count, Back / Next. Targets found by `GlobalKey`s added to: Home's Left to spend block, the + button, the first Recent row, the Budget tab, the sidebar (open it for stop 5), the sidebar's Settings gear (stop 6). The overlay absorbs all other taps. Fade only under `Motion.reduced`; spotlight moves with `Motion.medium`/`Motion.easeOut` otherwise. "End tour" or Next on the last stop: set `FirstRun.done`, leave the scope, `go(Routes.finance)` on real data.
- `lib/features/finance/data/wallet_sync.dart`: skip a run while `tourActiveProvider` is true.
- `lib/core/router/app_router.dart`: routes `/welcome`, `/welcome/split`, `/welcome/budget`, `/welcome/tour` with `AppTheme.night()`. Extend `authRedirect` with `FirstRun firstRun`: signed in and `pending` → `/welcome`; `budgetDone` → `/welcome/tour`; `done` → current behaviour. Existing users: on sign-in, if `firstRun == pending` and `firstDataMonth() != null`, set `done` quietly before redirecting (do it in the router's refresh listenable, not in `authRedirect`, which stays pure). Unit tests in `test/core/` for every branch.
- `lib/features/settings/presentation/settings_screen.dart`: "Replay intro" row above Sign out, opens `/welcome/tour` without changing `firstRun`.

### 3. Renders and tests
- `dev/screens_test.dart`: add `first_run` test: income, split_choice, starter_budget, starter_budget_over, and tour stops 1–6, with rings on the tapped controls. Use the fake auth with `FirstRun.pending`.
- Widget tests in `test/features/onboarding/`: split pick changes amounts, stepper clamps 0–100, over-planned disables save, skip saves income only, tour Next/Back/End, End tour sets `done`, nothing calls the real repository during the tour.

### Order
Backend part 1 and the Flutter screens in parallel (screens use the fake auth and `FixtureFinanceRepository`), then the tour and router, then QA, then map-keeper swaps the first-run App Map board to real renders.
