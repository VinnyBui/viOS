# Fitness home refresh: trained-day disc and Repeat card grid

Build values read from the artboard source of two approved mocks on the Mockups canvas: "Fitness · Trained-day marker · Approved" (Activities "This week", Progress calendar) and "Fitness · Repeat a workout · Approved" (Record, and Record typing "pu"). Values map to existing tokens. A value with no token, or one that disagrees with the brief or the app, is marked **FLAG** and collected at the end.

## 1. Context

- This week on Activities and the Progress calendar show a trained day as a solid disc in that day's workout colour with the date number inside, replacing the paper-white dot with a 3px ring (`RingDot`).
- Record lists past workouts to repeat as a two-column card grid. Each card carries the workout's colour tile and a body figure with the trained muscles lit, on the 10 workout colours (`FitnessColors.workout`).

## 2. Approved mock values

Colour tokens: ground `NightColors.ground` #111111, card `NightColors.card` #1C1C1C, rule `NightColors.rule` #2C2C2C, ink `AppColors.ink` #F6F2E8, inkSoft `AppColors.inkSoft` #C2C2C2, inkMuted `AppColors.inkMuted` #9C9C9C, record `FitnessColors.record` #D0453A.

### 2.1 The solid disc (This week and Progress calendar)

Widget today: `RingDot` in `fitness_widgets.dart`, used by `_ThisWeek` in `activities_screen.dart` and `_DayCell` in `progress_screen.dart`. It becomes one solid disc with no ring.

| Part | Value | Token |
|---|---|---|
| Disc size | 36 x 36 (r 18) | same as `RingDot` |
| Disc fill | the day's workout colour; the first workout's if there were several (mock note: "Tue 15, Wed 16 and Thu 17 have two workouts. The disc shows the first one.") | `FitnessColors.workout[slot]`, via `workoutColour` |
| Number inside | day of month, centred, Geist 600 14px / 1.43 / 0.1px, tabular digits | `labelLarge` + `fontWeight w600` + `AppFonts.tabular` (as `_DayCell` has now) |
| Number colour on a disc | #111111 | `NightColors.ground` (4.5:1 or better on all 10 colours) |
| Weekday label (This week) | Geist 500 12px / 1.33 / 0.5px, soft ink, 8px under the disc | `labelMedium`, `AppColors.inkSoft` |
| Today's label | "Today", 600, paper white | `labelMedium` w600, `AppColors.ink` (as now) |
| This week header | "THIS WEEK" label, then "5 days · 7h 53m" in `bodySmall`, 12px gap, 12px under the row | `SectionLabel`, `bodySmall` (unchanged) |
| Calendar cell | 44px tall, disc centred | unchanged |

**Today, trained:** the disc plus a separate outline ring around it, outside the disc. Outline centre-line radius 20.5 (diameter 41), stroke 1.5, no fill, paper white. The gap between disc edge and ring is 1.75px and the ring's outer edge is 42.5px across. It overflows the 36 box, so the cell must not clip it. The 44px calendar row and the This week label gap (8px) leave room. The label under it reads "Today".

**Today, untrained:** not drawn in the mock. Keep what the app does now: a 1.5px paper-white outline on the 36px circle with a soft-ink number. **FLAG**

**Past untrained days** (Progress: 3, 6, 11): nothing drawn, only the number in soft ink (`AppColors.inkSoft`, `labelLarge` w600 tabular). No disc, no fill. This week draws no untrained past day in the mock, so it follows Progress: the card-coloured filled dot `_ThisWeek` draws today goes away. **FLAG**

**Days to come** (Progress 19 to 31, This week Sat and Sun): a 1px outline circle, r 17.5, `NightColors.rule`, no fill; number in `AppColors.inkMuted` (Geist 600 14 tabular). The outline is solid, not dashed. **FLAG** DESIGN.md says "days to come dashed".

Spoken labels: none shown in the mock (no aria or role attributes). Keep the existing `Semantics` on This week and the calendar, which already name the workout on each trained day. The numbers inside discs stay out of the tree (`excludeSemantics`).

### 2.2 The Repeat card

Widget today: `_Row` in `record_screen.dart` per past workout. It becomes a card in a grid. A new private card widget is needed. Body figures come from `BodyFigure` / `BodyArt` in `body_figure.dart`.

| Part | Value | Token |
|---|---|---|
| Section label | "Repeat a past workout" (typed: "Or repeat" as now), 28px above, 8px below, 24px side padding | `SectionLabel` |
| Grid | 2 equal columns, 12px gap both ways, rows stretch to the tallest card, 24px side padding, 8px above (16px total under the label) | like `BodyTileGrid`, but gap 12 |
| Card width | (390 - 48 - 12) / 2 = 165 | |
| Card | fill #1C1C1C, radius 14, padding 16 all round, a column with 12px between the header and the text | `NightColors.card`, 14px |
| Header | a wrapping row: the colour tile, then the figures pushed to the right edge (margin-left:auto); 8px gap in both directions | |
| Colour tile | 40 x 40, radius 12, fill the workout colour, a 20px dumbbell in #111111, centred | `FitnessColors.workout[slot]`, `NightColors.ground`. 12px is the existing workout-tile radius in DESIGN.md. **FLAG** (not 14) |
| Name | Geist 700 16 / 1.5 / 0.15, paper white. Wraps freely (the mock wraps "Upper body push, pull and finisher with extra volume" over several lines in 133px). No max lines, no ellipsis | `titleMedium`, `AppColors.ink` |
| When line | 4px under the name, Geist 400 12 / 1.33 / 0.4, tabular, soft ink: "Today", "Yesterday", "2 days ago", "13 days ago" | `bodySmall`, `AppFonts.tabular` |
| Count line | directly under, same style: "6 exercises" (`plural`) | `bodySmall` |
| Tap | the whole card repeats the workout; haptic `selectionClick` as now | |

The brief gave one line, "5 days ago · 6 exercises". The mock draws two stacked lines (when, then count). The mock is the source: two lines. **FLAG**

Beyond "13 days ago" the mock gives no format; `dayDate` ("Mon 16 Nov") is what the app shows now. Needs a decision for old workouts (30 days, a year). **FLAG**

**Figure size and placement** (all at `BodyFigure` with `detail` off, since `detail` turns on from width 80; the fine lines are not drawn):

| Case | Size per figure | Crop (viewBox on the 400-wide figure) |
|---|---|---|
| One view, torso, delts-to-arms or legs crop | 52 x 78 | the crop's 2:3 box (230 x 345, or 280 x 420) |
| Two views | 38 x 57 each, 4px apart | each view's 2:3 crop |
| Full-body figure (one or two) | 31 x 78 each, 4px apart | 40, 20, 320, 800 (2:5) |

The figures sit right-aligned in the header, top-aligned with the tile.

**One view or two:** one view when every lit muscle, main and helper, is on one side of the body. Two views (front and back) when the workout lights muscles on both sides. In the mock that gives: Pull and abs, Upper body push/pull, Back and biceps and Full body show two; Shoulders, Chest day, Glutes and hamstrings, Arms and Legs show one; Core and mobility shows one all-grey figure. The mock does not state a rule and the order of the two views varies (Pull and abs has back then front, Upper body has front then back). Inferred; needs confirming. **FLAG**

**Crop per view** (as drawn). Each is a `BodyArt.crop` Rect:

| Mock viewBox | Used for | Existing? |
|---|---|---|
| 85 85 230 345 | torso: chest, back, upper body | yes, `BodyArt._torso` |
| 85 150 230 345 | core | yes, `BodyArt.group(core)` |
| 60 60 280 420 | shoulders | yes, `BodyArt.group(shoulders)` |
| 60 100 280 420 | arms | yes, `BodyArt.group(arms)` |
| 85 350 230 345 | legs, front | yes, `BodyArt.group(legs)` |
| 85 380 230 345 | glutes and hamstrings, back | **no** (nearest are `_leg(304)` / `_leg(370)`, 210 x 315) **FLAG** |
| 40 20 320 800 | the whole body | **no** **FLAG** |

When the lit muscles of a side span more than one group, the mock uses the torso crop (Upper body) or the full body (Full body). That rule is inferred. **FLAG**

### 2.3 The lit-figure rules

All painted by `_BodyPainter`; the edge and body colours are already what the mock draws (head, neck and body #2C2C2C = `NightColors.rule`; region edge #111111 at 1.4 stroke = `NightColors.ground`).

- **Main muscles:** the region fill is the workout's full colour, `FitnessColors.workout[slot]`.
- **Helper muscles:** the region fill is the workout colour mixed toward `NightColors.card`.
- **Unlit muscle:** paper white at 15% over the body grey, which is what the painter does now (`AppColors.ink.withValues(alpha: 0.15)`, about #4A4A48).
- **Unmatched workout** (no exercise links to a muscle, "Core and mobility" in the mock): one full-body front view, 31 x 78, every region unlit. `BodyFigure(lit: false)`.

**Tint formula.** For each workout colour `c`, the helper tint is `lerp(c, NightColors.card, t)` with `t` the largest value, in steps of 0.001, for which the tint holds at least 3.05:1 contrast (WCAG relative luminance) against `NightColors.card`. This clears the 3:1 bar with a small margin. The ten constants below are the build values; compute nothing at runtime.

| # | Colour | Full | Tint | Contrast of tint vs #1C1C1C |
|---|---|---|---|---|
| 0 | violet | #8A6CE8 | #6F59B6 | 3.07 |
| 1 | amber | #C68C1C | #85621C | 3.05 |
| 2 | green | #2E9A6A | #297553 | 3.05 |
| 3 | orange | #D0682C | #9F5428 | 3.06 |
| 4 | magenta | #C65292 | #A4477A | 3.05 |
| 5 | olive | #7E9C2E | #5C6F28 | 3.05 |
| 6 | gold | #E3C94A | #746830 | 3.06 |
| 7 | lime | #9FD04A | #597031 | 3.07 |
| 8 | orchid | #C07AD8 | #845793 | 3.06 |
| 9 | sand | #C2A67C | #75664F | 3.06 |

Nine tints are read from the mock. Magenta is not lit in any card, so #A4477A comes from the formula. Amber and orange in the mock sit one step off the formula (it gives #86621C and #A05428); the mock's values are used. The full colours measure 4.08:1 or better against #1C1C1C. **FLAG** The tints have no token (see below).

**Code changes this implies.** `BodyArt` holds one `color` and one `lit` set (group colour from `bodyColor`). A card needs the workout's colour rather than the group's, two sets of regions (main and helper) and a tint colour. **FLAG**

### 2.4 Order and typing

- **Order:** longest since last done first. The mock lists the opposite (Today, Yesterday, Yesterday, 2 days ago, ... 13 days ago: most recent first, as `pastByName()` returns now). The mock disagrees with the rule in the brief, so one of them needs changing. **FLAG**
- **Typing filters the cards.** Same match as now: the typed text, ignoring case, inside the name (`contains`). In the mock, typing "pu" leaves "Pull and abs" and "Upper body push, pull and finisher with extra volume" ("pu" in "push"). Cards keep their order and sit in the same grid (a single card sits in the left column). The field's focus underline and cursor are `FitnessColors.record` through `AppTheme.fitness()` (2px underline), as now.
- **"Start “…”" row stays as it is now:** `_Row` with the add icon, "Start “pu”" in `bodyLarge` 700, "New, empty workout" under it, above the section label; when the name exists, "Repeat X" and "Start “…” empty" first. The mock draws it differently: under the grid, a 1px `NightColors.rule` line above (16px margin), no icon, subtitle "Empty workout", "Start" label in soft ink `labelLarge` 600 at the right, no trailing "Repeat". It does not follow the brief. **FLAG**
- The exact-match workout stays out of the card list (as now), since "Repeat X" row covers it. Not drawn in the mock.
- No past workouts: the existing line "Workouts you save show up here to repeat." Not drawn in the mock.

### 2.5 Narrow width

The header row wraps. At 390dp the card has 133px inside: tile 40 + 8 + two 38px figures with a 4px gap (80) = 128, which fits on one line. At 320dp the card is 130px wide, 98px inside; the figures (up to 80px) drop to a second line, and stay right-aligned (margin-left:auto) with 8px between lines. Name and lines follow below unchanged. The mock shows only 390; this is what its CSS (`flex-wrap`, `gap:8px`, `margin-left:auto`) does. Flutter's `Wrap` cannot right-align a wrapped line next to a tile, so it needs a `LayoutBuilder` or a `Flow`. **FLAG** Big text is not shown; a name wraps and the cards in a row grow to the tallest.

### 2.6 Semantics and spoken labels

None are shown in the mock. Proposed, as `BodyTile` does: each card is one button, label "Pull and abs, today, 6 exercises" (name, when, count), `excludeSemantics: true`, the figures and tile decorative (`BodyFigure` is documented as decorative). **FLAG** (proposed, not from the mock)

## Owner decisions (settle the flags above)

- **Order:** most recent first, as the mock draws it and as `pastByName()` returns now. No re-sort.
- **"Start “…”" row:** keep today's rows above the grid, unchanged. The mock's row under the grid is not built.
- **Helper tints:** approved, and added to DESIGN.md as `FitnessColors.workoutTint`.
- **Flags settled by the main session:** (1) today untrained keeps the 1.5px ink outline; (2) past untrained days on This week show the number in soft ink only, like Progress; (3) days to come use a solid 1px `NightColors.rule` outline (as the code does now; DESIGN.md gets corrected at close-out); (4) the tile stays at 12px; (5) when and count go on two lines, and anything older than 13 days shows `dayDate`; (7) add the two crops to `BodyArt`, and when a card has two views, front comes first; (11) use a `LayoutBuilder`; (12) the semantics follow 2.6 as proposed.

## Implementation plan

Branch `fitness-exercise-library` (the owner's choice: one PR with the library). Already done in the main session: 10 colours in `FitnessColors.workout`, `workoutPaletteSize = 10`, migration `20261215092449_fitness_ten_workout_colours` (applied live), colour tests updated, DESIGN.md colours and tints.

1. **Theme.** Add `FitnessColors.workoutTint` (10 constants from 2.3) in `lib/core/theme/app_theme.dart`, next to `workout`. Add `Color workoutTint(FitnessLog, String name)` next to `workoutColour` in `fitness_widgets.dart`.
2. **Solid disc.** In `fitness_widgets.dart`, replace `RingDot`/`_RingPainter` with `DayDot({required Color colour, Widget? child, bool today = false})`. It draws a 36px filled circle and, when `today`, a 1.5px ink ring at radius 20.5 outside the disc, without clipping. Use it in `_ThisWeek` (`activities_screen.dart`): a trained day shows the date number inside (`labelLarge` w600 tabular, `NightColors.ground`), and a past untrained day shows the number in `inkSoft` with no fill. Use it in `progress_screen.dart` (~line 332) too. Keep the existing `Semantics` labels.
3. **Muscles of a workout.** In `lib/features/fitness/domain/fitness.dart`, add `({Set<Muscle> main, Set<Muscle> helper}) musclesOf(Workout w)` on `FitnessLog`. It goes through `w.exercises`, takes each exercise's effective primary and secondary muscles (the user's own muscles if set, else the library entry's; reuse whatever `exercises_screen`/`Exercise` already uses), skips unlinked exercises with no muscles, and removes from helper anything that is also a main muscle. Add unit tests in `test/features/fitness/`.
4. **Body figure.** In `body_figure.dart`, add `BodyArt.workout({required bool back, required Set<Muscle> main, required Set<Muscle> helper, required Color colour, required Color tint})`. It picks the crop by 2.2 (single group → the group's crop; legs back → `Rect.fromLTWH(85, 380, 230, 345)`; more than one group on a side → `_torso` if all are upper body, else full body `Rect.fromLTWH(40, 20, 320, 800)`). Teach `_BodyPainter` to fill helper regions with `tint`. Add `List<BodyArt> workoutViews(...)`: front if any lit muscle is on the front, back if any is on the back, front first; an all-grey full-body front view when nothing is lit.
5. **Repeat cards.** In `record_screen.dart`, replace the `for (final w in shown) _Row(...)` list with a 2-column grid (`_RepeatCard`, private, same file), following 2.2 and 2.5 exactly. The order is `shown` as it is. Keep the `_Row`s above it, and keep the empty-state line.
6. Run `dart format`. QA runs `flutter analyze` and `flutter test`. Add Record cards and the solid disc to `dev/screens_test.dart` renders, and add worst-case cases (a long name, 320dp, 200% text, an unmatched workout, 10 colours) to `test/features/fitness/worst_case_test.dart`.

## 3. Not in scope

- History grouping and filter chips on Record were rejected.
- Nothing else on Activities, Progress or Record changes (Past 12 weeks, the key, the stats, the field, the workout list).

## 4. Flagged values

1. Today, untrained: not in the mock; keep the 1.5px ink outline.
2. Past untrained on This week: not in the mock; follow Progress (number only).
3. Days to come are solid outlines; DESIGN.md says dashed.
4. Colour tile radius 12, not 14 (DESIGN.md allows it for workout tiles).
5. Card when-line and count on two lines in the mock, one line in the brief; no format for old dates.
6. Helper tints (10 hexes) have no token. They need a place in `FitnessColors` and in DESIGN.md first, which only the owner approves.
7. Two crops are not in `BodyArt`: 85 380 230 345 and 40 20 320 800. The one-view/two-view rule, the view order and the crop for mixed groups are inferred.
8. `BodyArt` needs the workout colour, a helper set and a tint.
9. Order: the mock shows most recent first, the brief says longest since last done first.
10. "Start “…”" row: the mock differs from the current row the brief keeps.
11. The right-aligned wrap needs custom layout in Flutter.
12. Card semantics are proposed.
13. DESIGN.md lines for Activities (This week), Progress (calendar) and Record still describe the paper-white ring dot and the one-line Repeat list.

## Change after the build: one turning body per card (owner's request)

Approved canvas row: "Fitness · Repeat card: one body · Approved" (replaces the two-figure row). It supersedes the two-view figure in 2.2–2.3.

- **One figure per card,** 78px tall: the single-view size, so cards grow by about 21px where they had two 57px figures. It sits where the two figures were, right-aligned in the header.
- **Colour per body group, not per workout:** a main muscle fills with `bodyColor(group)`, and a helper muscle with `FitnessColors.workoutTint` at that group's slot. The tile keeps the workout colour.
- **Crop:** one crop is used for both sides, so the figure doesn't jump when it turns. It's the smallest crop that covers every lit muscle on either side: a group crop if there's one group, `_torso` if they're all upper body, otherwise the full body.
- **Turning:** only when muscles are lit on both sides. The front comes first and stays drawn underneath. The back layer fades in over it, holds, then fades out. Cycle 8 s (new token `Motion.bodyTurn`), fade 450 ms (`Motion.monthTurn`) with `Motion.easeInOut`, each side held about 3.55 s. Cards start offset by `Motion.stagger` × index in grid order. Use one shared ticker or controller for the screen, not one per card. Pause when the route isn't visible (TickerMode handles this).
- **One-sided or unmatched card:** a static figure (unmatched means an all-grey full-body front).
- **Reduced motion** (`Motion.reduced(context)`): no turning. Hold the side with more main muscles, with ties going to the front.
- Card semantics stay unchanged; the figure is decorative.
