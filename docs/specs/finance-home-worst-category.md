# Finance Home: worst overspent category in the header

Status: drafting mocks. Canvas page: "Worst category header".

## Why
The owner was asked what matters more than today's headline (all expense budgets minus all expense spending, "Left to spend" / "Over budget"). Answer: "How about category causing trouble?" They then said yes to the proposal below, to be confirmed with mocks.

## What the header says
Only expense categories count, as today. Bills, savings, debt and income don't.

| State | Header | Example |
|---|---|---|
| One over | The category and how much it's over | Eating out, $90.00 over |
| Several over | The one over by the most dollars, plus a small count | Eating out, $90.00 over, +2 more |
| None over | The one closest to its limit, by share used | Groceries, 85% used ($60.00 left) |
| Exactly at budget | Counts as closest to its limit, not over | Groceries, 100% used ($0.00 left) |
| Nothing spent yet | No category to name: fall back to the total left | $1,450.00 left to spend |
| Past month | Same rules, past wording | Eating out ended $64.10 over |
| No budget | Unchanged (`_NoBudgetBody`) | |

- A category with a $0 budget and any spending is over by all of it. With no spending it's ignored.
- Ties: over by the same amount, higher share of budget first, then plan order. Same share used, fewer dollars left first, then plan order.
- Seal red only when something is over.
- Tapping opens the breakdown: every expense category, over ones first by dollars over, then the rest by share used, each with spent, budget and a bar.

## For the mocks to settle
1. Does the total left/over stay visible in the header, and where?
2. What the tap opens (sheet, or expand in place).

## Existing pieces
- `lib/features/finance/presentation/finance_home_screen.dart`: `_MonthBody` header, `_CountUp`, `monthSummary`, `closedSummary`, `_CardRow` (cards already show each category's own over/left), `_DueCard`, `_SpendLine` just below the header.
- `lib/features/finance/domain/finance_month.dart`: `overBudget`, `spentCents`, `leftToSpendCents`.
- `lib/features/finance/presentation/analytics_widgets.dart`: `BudgetLine` (bar and "over · budget" line). `due_sheet.dart`: the sheet pattern.
- `lib/features/onboarding/presentation/tour.dart:47`: the tour explains "Left to spend"; its copy must change with the header.

No database change.

## Filter tiles
The owner also asked for tile changes. Drafts on the same canvas page: Tiles 1 "Over first" (same design, over categories first by dollars over), Tiles 2 "Over stands out" (also a red edge and larger amount), Tiles 3 "Compact" (one-line pills). Waiting for the pick. 2 and 3 need a `DESIGN.md` addition.

## Code comments
No comments on self-explanatory code. Comment only where the code is complicated or depends on another tool. Every agent that writes code for this feature follows this, tests included.

## Picks
Header **B** (category plus total) and **Tiles 2** (over first, stands out). No database change.

## Implementation plan

### `domain/finance_month.dart`
- `int overCents(Category c)`: `spentCents - budgetCents`.
- `List<Category> get expensesByTrouble`: over ones first (most dollars over, then higher share used, then plan order); then the rest by share used (higher first, then fewer dollars left, then plan order). A $0 budget with no spending has share 0 and sorts last. Build `overBudget` on top of it or leave it; use one ordering everywhere.
- `List<Category> get expensesOverFirst`: the over ones in the order above, then the rest in **plan order** (for the tiles).
- `int usedPercent(Category c)`: floor, so 99.9% reads 99. 100 when spent equals budget.

### Header, in `finance_home_screen.dart` `_MonthBody` (replaces label, total and note; keep `tour?.leftToSpend` key on the whole block, `_Rise`, padding 24,24,24,0)
1. Name row (`Wrap`, spacing 12/4, min height 28): category name `bodyLarge` 600 ink + 18px `chevron_right` inkSoft. Past month: "<name> ended" when over. If n > 1 over, a "+{n-1} more ›" pill: `NightColors.card` stadium, 28px high (48px tap target is the whole header), `labelLarge` 600.
2. 4px, then `displayLarge` in a `FittedBox(scaleDown)`: "$90.00 over" (seal) or "85% used" (ink). The money part counts up with `_CountUp` (give it a suffix); percent doesn't.
3. Nothing over only: 8px, "$60.00 left" `bodyLarge` 500 `NightColors.note`.
4. 16px, 1px `NightColors.rule` line, 12px: label `bodyMedium` inkSoft: "Left overall" / "Over budget overall" (total negative) / "Unspent" (past, not negative). Then a `Wrap` with `spaceBetween`, bottom aligned: the amount `displaySmall` (36px, check the theme; -1px) ink, or seal with the positive value when negative, never truncated; and, current month only, "9 days to go" / "1 day to go" / "Last day of the month" `bodyLarge` 500 note, 8px bottom padding.
- No expense spending at all this month: show only today's block without the category: "Left to spend" (past: "Unspent"), the total in `displayLarge`, the days line. Not tappable.
- Otherwise the whole block is one button (`PressIn` or the existing press widget, merged semantics, tap hint "See every category") opening the breakdown sheet.
- Remove `monthSummary`, `closedSummary` and their tests once unused.

### Breakdown sheet, new `presentation/breakdown_sheet.dart`
Same `showModalBottomSheet` setup as `showDueSheet` (`NightColors.card`, drag handle, root navigator, scroll controlled, safe area), scrollable. Takes the month to watch `financeMonthProvider`. Title "Expense categories" (`headlineSmall`/the 24px Playfair role). One row per `expensesByTrouble`, 12px vertical padding, `NightColors.rule` dividers: name `bodyLarge` and, right, "$90.00 over" (seal) or "$82.00 left" (ink) in `titleMedium`; 8px; 6px bar radius 3, track `NightColors.rule`, `spendColor`; 6px; "$290.00 of $200.00" `bodySmall`. Rows are not tappable. Sides 24px. Long names wrap; amounts never cut.

### Tiles, `_CardRow` / `_Card`
- Order: `month.expensesOverFirst`. Colours stay from `CategoryColors(month.categories)`.
- Over expense tile: amount line in `titleMedium` seal, and a 1px `AppColors.seal` edge. Selected keeps the 2px `AppColors.outline` border instead. Bills, Savings, Debt and Income tiles are unchanged.
- The tile reorder must not move the row's scroll position in a surprising way when an entry pushes a category over; no extra animation.

### Also
- `onboarding/presentation/tour.dart:47`: "The top shows the category to watch and what's left overall. The line under it follows what you spend each day."
- `DESIGN.md` "### Home (finance…)": describe the new header, sheet and over tiles (replace the old header and note sentences).
- `dev/screens_test.dart`: add the breakdown sheet shot, with a numbered ring on the header in the Home shot.
- Tests: ordering rules (ties, $0 budget, exactly at budget), header states (one over, several, none, nothing spent, negative total, past month), sheet opens on tap, tile order and edge. Update tests that look for "Left to spend" as a loaded-marker.
