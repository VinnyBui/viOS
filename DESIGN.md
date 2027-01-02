---
name: viOS
description: A personal hub for day-to-day life on night screens. Black, with at most one cobalt surface, for anything that holds data; plain black for login.
colors:
  night-ground: "#111111"
  night-card: "#1C1C1C"
  night-rule: "#2C2C2C"
  night-pressed: "#080808"
  night-note: "#D5DDF2"
  cobalt: "#00216A"
  light-bright: "#1A5BD6"
  light-deep: "#00429E"
  spend-line: "#3E7BF0"
  tile-azure: "#3E7BF0"
  tile-periwinkle: "#5679C2"
  tile-steel: "#2A6AA8"
  tile-iris: "#5B5FC7"
  tile-slate: "#53709A"
  tile-income: "#1B6F63"
  chart-savings: "#1F8FB5"
  chart-bills: "#D9622B"
  chart-debt: "#D55181"
  ink: "#F6F2E8"
  ink-soft: "#C2C2C2"
  ink-muted: "#9C9C9C"
  outline: "#7FA2E0"
  seal: "#FF97A0"
  teal: "#7FD6C9"
  caution: "#F2C94C"
  fitness-record: "#D0453A"
typography:
  display-total:
    fontFamily: "Geist"
    fontSize: "57px"
    fontWeight: 700
    lineHeight: 1.05
    letterSpacing: "-1.5px"
    fontFeature: "tnum (tabular digits, set in the theme)"
  display-entry:
    fontFamily: "Geist"
    fontSize: "76px"
    fontWeight: 700
    lineHeight: 1.05
    letterSpacing: "-2px"
    fontFeature: "tnum (tabular digits, set in the theme)"
  display-wordmark:
    fontFamily: "PlayfairDisplay"
    fontSize: "88px"
    fontWeight: 800
    lineHeight: 0.95
    letterSpacing: "-4px"
  display-small:
    fontFamily: "Geist"
    fontSize: "36px"
    fontWeight: 700
    lineHeight: 1.22
    letterSpacing: "-1px"
  headline-large:
    fontFamily: "PlayfairDisplay"
    fontSize: "32px"
    fontWeight: 800
    lineHeight: 1.25
    letterSpacing: "-0.5px"
  headline-medium:
    fontFamily: "PlayfairDisplay"
    fontSize: "28px"
    fontWeight: 800
    lineHeight: 1.29
    letterSpacing: "-0.3px"
  headline-small:
    fontFamily: "PlayfairDisplay"
    fontSize: "24px"
    fontWeight: 800
    lineHeight: 1.33
    letterSpacing: "0px"
  title-large:
    fontFamily: "PlayfairDisplay"
    fontSize: "22px"
    fontWeight: 600
    lineHeight: 1.27
    letterSpacing: "0px"
  title-medium:
    fontFamily: "Geist"
    fontSize: "16px"
    fontWeight: 700
    lineHeight: 1.5
    letterSpacing: "0.15px"
  title-small:
    fontFamily: "Geist"
    fontSize: "14px"
    fontWeight: 500
    lineHeight: 1.43
    letterSpacing: "0.1px"
  body-large:
    fontFamily: "Geist"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: "0.5px"
  body-medium:
    fontFamily: "Geist"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: 1.43
    letterSpacing: "0.25px"
  body-small:
    fontFamily: "Geist"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: 1.33
    letterSpacing: "0.4px"
  label-large:
    fontFamily: "Geist"
    fontSize: "14px"
    fontWeight: 500
    lineHeight: 1.43
    letterSpacing: "0.1px"
  label-medium:
    fontFamily: "Geist"
    fontSize: "12px"
    fontWeight: 500
    lineHeight: 1.33
    letterSpacing: "0.5px"
  label-small:
    fontFamily: "Geist"
    fontSize: "11px"
    fontWeight: 500
    lineHeight: 1.45
    letterSpacing: "0.5px"
rounded:
  base: "14px"
  pill: "9999px"
spacing:
  xs: "8px"
  sm: "12px"
  md: "16px"
  lg: "20px"
  xl: "24px"
  xxl: "32px"
components:
  button-primary:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.night-ground}"
    typography: "{typography.title-medium}"
    rounded: "{rounded.base}"
    height: "56px"
  button-primary-disabled:
    backgroundColor: "{colors.night-rule}"
    textColor: "{colors.ink-muted}"
  button-outlined:
    backgroundColor: "transparent"
    textColor: "{colors.ink}"
    typography: "{typography.title-medium}"
    rounded: "{rounded.base}"
    height: "56px"
  button-text:
    textColor: "{colors.ink}"
    typography: "{typography.label-large}"
  fab:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.night-ground}"
    rounded: "{rounded.base}"
    size: "56px"
  card:
    backgroundColor: "{colors.night-card}"
    rounded: "{rounded.base}"
    padding: "16px"
  pill:
    backgroundColor: "{colors.night-card}"
    textColor: "{colors.ink}"
    typography: "{typography.label-large}"
    rounded: "{rounded.pill}"
    height: "48px"
  input:
    backgroundColor: "{colors.night-card}"
    textColor: "{colors.ink}"
    typography: "{typography.body-large}"
    rounded: "{rounded.base}"
    padding: "18px 16px"
  list-row:
    textColor: "{colors.ink}"
    typography: "{typography.body-large}"
    padding: "12px 0"
  snackbar:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.night-ground}"
    typography: "{typography.body-medium}"
---

# Design System: viOS

## Overview

**Creative North Star: "Black, with cobalt"**

viOS is a personal hub for day-to-day life: money and training now, more modules later. It's used by the owner and a few family members, each signed in to their own data, so screens speak to whoever is signed in and never assume one person's names or habits. Every screen that holds data is a **night screen**: black and paper white, with each module adding its own colour (cobalt for Finance, red for Fitness). A finance screen has at most one cobalt surface, a cobalt card. The finance tabs (Home, Budget, Split) have none; their content sits straight on black. Two soft lights drift slowly across the cobalt and a faint grain gives it texture. Content sits on black as quiet cards and hairline-ruled rows. **Login** is plain black too, with no module colour.

The page is quiet and typographic. Playfair Display carries the wordmark, screen titles and section heads; Geist carries reading text, controls and every number, with tabular digits so amounts line up. Colour is spent sparingly: paper white and neutral greys do most of the work, teal means income or good news, seal red means over-limit or error, and cobalt, tile and chart colours are identity, never signals.

Density is phone-first and thumb-led: 24px side margins, the main action bottom right or in the bottom third, the headline number left open above. Depth is tonal and textured, never shadowed.

**Key characteristics:**
- Night screens (`AppTheme.night()`) for anything with data; `AppTheme.login()` for login. Applied per route in `app_router.dart`. Neither follows the system light/dark setting.
- A big number up top, one plain-language line under it, then cards and rows.
- Serif for titles, sans for reading and every figure; tabular digits.
- One primary action per screen, in paper white on night.
- Two shapes: 14px for cards and buttons; full pills for the month and tool pills. The module sidebar and every bottom sheet have 24px corners.
- Short, strong ease-out motion that drops movement (keeps fades) under reduced motion.

## Colors

Black and neutral greys, one colour per module (cobalt for Finance, red for Fitness), two signals, and a separate set of identity colours. Only colours the screens use are listed.

### Night (every data screen)
- **Night Ground** (`night-ground` #111111): the scaffold.
- **Night Card** (`night-card` #1C1C1C): cards, tiles, pills, sheets, fields, menu rows; anything lifted off the ground.
- **Night Rule** (`night-rule` #2C2C2C): hairlines between rows, progress tracks, the lifted "All transactions" card, the unassigned donut slice.
- **Night Pressed** (`night-pressed` #080808): a row sinking under the finger (`PressIn`), darker than the ground.
- **Night Note** (`night-note` #D5DDF2): the one plain-language line under a headline number.
- **Ink** (`ink` #F6F2E8, paper white): the one white. Text, titles, headline numbers, icons, and the primary action's fill (with a `night-ground` label).
- **Soft Ink** (`ink-soft` #C2C2C2): subtitles, small text, idle icons, chevrons.
- **Muted Ink** (`ink-muted` #9C9C9C): hints and disabled text only, so "off" reads as off.
- **Outline** (`outline` #7FA2E0): resting field underlines, outlined-button borders, the text cursor and selection.

### Cobalt (Finance)
- **Cobalt** (`cobalt` #00216A): Finance's colour, and the one colourful surface on a finance screen. Too dark for text or outlines on black (1.3:1), so it's only ever a fill.
- **The drifting light:** two soft lights, `light-bright` #1A5BD6 and `light-deep` #00429E, drift slowly across cobalt, out and back over `Motion.drift` (16s), with a faint fixed grain on top. They hold still under reduced motion.
- **Cobalt card** (`CobaltCard`): the category card on New entry. Cobalt with the drifting light, grain and a 1px paper-white hairline (20%) along its top edge.
- Split screens and the Entry sheet have no cobalt.
- **Lit cobalt bar:** a 4px tab underline, `light-bright` to `light-deep`, 2px round, over the `night-rule` hairline. Switching, its front edge leaves first and the back edge follows `Motion.stretchLag` later (`Motion.medium`, `Motion.easeOut` each way); under reduced motion it jumps. Split's Open/Settled tabs and Analytics's Categories/Places.
- **Spend line** (`spend-line` #3E7BF0): the daily spending line on Home, 1.5px, over a dotted fill in `light-bright` (70%), with the plan per day as a dashed `ink-muted` rule. Also the running spend line on Analytics.

### Red (Fitness)
- **Recording red** (`FitnessColors.record` `#D0453A`): Fitness has no cobalt surface. Its marks (bars) are paper white, with workout colours (below) on tiles and trained-day discs; red only means "a workout is being recorded": the dot in the Record button while one is open, and the dot beside "Recording". It also marks the open tab's icon in the bottom bar, and takes every role outline blue has on finance (focus underline, cursor, selection, control outlines), via `AppTheme.fitness()` on every fitness route. Fitness screens use no blue. Never a wash or glow, and never stands in for seal red.

- **Workout colours** (`FitnessColors.workout`): ten identity colours, given out per workout name in order of first use and repeating after ten. None is red (red means recording), blue (blue is Finance) or teal (teal means good news). Each carries `night-ground` text at 4.5:1 or better, so a date number can sit on it. A name's colour is the same on its Activities tile, its ring in This week and in the calendar, its blocks in Past 12 weeks and its workout screen; names match trimmed and ignoring case. Renaming keeps the workout's colour unless the new name already has one. They are listed in slot order, which is also the order they stack in a chart. Colour-blind separation is thin, so a colour never stands alone: stacked blocks have 2px gaps, Progress has a key, and a workout's name always sits beside its tile.
  - **Violet** `#8A6CE8`
  - **Amber** `#C68C1C`
  - **Green** `#2E9A6A`
  - **Orange** `#D0682C`
  - **Magenta** `#C65292`
  - **Olive** `#7E9C2E`
  - **Gold** `#E3C94A`
  - **Lime** `#9FD04A`
  - **Orchid** `#C07AD8`
  - **Sand** `#C2A67C`
- **Helper tints** (`FitnessColors.workoutTint`): one per workout colour, in the same slot order, for helper muscles on a lit body figure (main muscles take the full colour). Each is its workout colour mixed toward `night-card` until it holds just over 3:1 against `night-card`: violet `#6F59B6`, amber `#85621C`, green `#297553`, orange `#9F5428`, magenta `#A4477A`, olive `#5C6F28`, gold `#746830`, lime `#597031`, orchid `#845793`, sand `#75664F`. Never used for text.

### Signals
- **Teal** (`teal` #7FD6C9): income, positive change, and "on" states (switches, checkboxes).
- **Seal Red** (`seal` #FF97A0): over-limit and errors only. Over-budget totals, error text, the inline error row.
- **Caution** (`caution` #F2C94C): a spending bar at 50% of its budget. At 75% the bar turns the bills orange (`chart-bills`), and over the limit it is seal red; below 50% it stays soft grey. Applies to expense categories only; the Bills, Savings, Debt and Income card bars are always teal.

### Identity colours
- **Category tiles** (home): expense categories take the tile blues in order (azure #3E7BF0, periwinkle #5679C2, steel #2A6AA8, iris #5B5FC7, slate #53709A), each ≥3:1 under an ink icon; income uses dark teal (`tile-income` #1B6F63), so an ink icon stays readable; bills, savings and debt take their group's chart colour (below), so a bill looks the same on Home and in the budget donut.
- **Chart colours** (`ChartColors`, budget only): savings cyan `#1F8FB5`, bills orange `#D9622B`, expenses azure `#3E7BF0`, debt rose `#D55181`; unassigned `night-rule`; empty track `night-card`. A group's categories are lighter shades of its colour.
- **Faces** (Split): the signed-in user is ink; the rest take azure, steel, bills orange and iris in turn. Azure and orange carry `night-ground` initials, steel and iris carry ink.

### Login
`AppTheme.login()`, used only by login: night ground, paper-white ink and button with a `night-ground` label, soft ink for the tagline and field labels, paper-white field underlines, cursor and selection, seal red for errors. No cobalt and no blue.

Night is also the app's default theme, so new screens (settings included) start as night screens unless decided otherwise.

### Named rules
**The One Action Rule.** One primary action per screen: the paper-white FAB or a full-width paper-white button on night (also on login). Everything else is a pill, an outlined or text button, or a row. The one exception: Finance's month pill is paper white on a past month, as a state rather than an action.

**The Signal Rule.** Teal means positive, seal red means over-limit or error. Neither is decoration, and identity colours (cobalt, tiles, chart) never stand in for them.

**The One Cobalt Rule.** At most one cobalt surface per screen, a card. A screen can have none.

**The One White Rule.** Paper white is the only white. No pure #FFFFFF on night screens.

## Typography

**Display font:** Playfair Display (static instances, weights 700 and 800)
**Body font:** Geist (static instances, 400, 500, 600, 700; tabular digits switched on in the theme)

**Character:** a high-contrast serif gives titles an editorial voice; Geist keeps entry and numbers crisp and tight. Sizes stay on the Material 3 scale (scaled by the system font-size setting); only family, weight, tracking and colour are customised.

### Hierarchy
- **Display, total** (sans 700, 57px, -1.5px): the headline number on Home. Shrinks to fit rather than truncate.
- **Display, entry** (sans 700, 76px, -2px): the amount being typed on New entry, the only thing on that screen. Shrinks to fit.
- **Display, wordmark** (serif 800, 88px, -4px): "viOS" on login. Scales down rather than clip.
- **Display, small** (sans 700, 36px): secondary totals.
- **Headline** (serif 800, 32/28/24px): screen and group titles ("Bills"), section heads ("Recent"); `headline-small` is the module title and sheet titles.
- **Title, large** (serif 600, 22px): empty-state lines.
- **Title, medium** (sans 700, 16px): button labels, card names, row amounts.
- **Body** (sans 400, 16/14/12px): row titles, field text, messages; `body-small` in soft ink for subtitles and notes.
- **Label** (sans 500, 14/12/11px): pills, menu rows, the month pill (600), small labels.

### Named rules
**Serif heads, sans figures.** Serif for the wordmark, titles and section heads. Every number and control is sans, so figures stay tabular and align.

**Use the system scale.** Never hard-code font sizes on screens; pick a theme role so text follows the user's font-size setting.

## Layout

Single column. 24px side margins inside the safe area. Vertical rhythm steps through 8, 12, 16, 20, 24 and 32px. Rows are at least 48px tall (64px for rows you tap into); touch targets are at least 48px.

Never truncate an amount: shrink it to fit, or move it under its label at large text. Long names wrap. At 320dp and 200% text nothing overflows; side-by-side items wrap onto a second line instead (the top bar's month drops under the module title, pill labels wrap).

## Elevation & depth

Flat and tonal. No shadows: things lift by sitting on `night-card` over `night-ground`, and rows are divided by 1px `night-rule` hairlines. Cobalt surfaces add the only texture: the drifting light, grain and a top hairline of light. Menus and sheets dim what's behind them with a 60% `night-ground` scrim. Snackbars invert to ink on ground.

## Shapes

- **14px** on cards, tiles' outer boxes, buttons, the FAB, menu rows and the top corners of fields. Category icon tiles use 12px.
- **24px** on the module sidebar's right corners and on the top corners of every bottom sheet.
- **Pill** (fully rounded) for the month pill and tool pills only.
- Fields are open at the top and close on a single underline (1px at rest, 2px focused).

## Components

### Buttons
- **Primary:** full width, 56px, ink fill with a `night-ground` `title-medium` label. Disabled: `night-rule` fill, muted ink label. Presses scale to 0.97 (140ms, strong ease-out); a saving state cross-fades the label to a 20px spinner.
- **Outlined:** transparent, ink label, 1px outline border.
- **Text:** ink `label-large`; soft ink for quiet secondary actions (Sign out).
- **FAB:** 56px, ink fill with a ground-coloured +, bottom right. It's the screen's one primary action.

### Pills
- **Month pill:** `night-card`; `label-large` 600. On Finance it opens the month sheet; on a past month it stays paper white with a `night-ground` label until you return to the current month.
- **Filter pill:** `night-card`, 48px tall, a `label-large` 600 label and a 16px ✕. Home's "From wallet".

### Fields
A `night-card` fill (none on login, where the field sits straight on the ground) with 14px top corners and an underline: label in soft ink, underline paper white at rest and 2px outline blue while focused (login: paper white, 2px while focused), outline-blue cursor (login: paper white). Errors turn the underline seal red and put the message under it in seal-red `body-small`, wrapping to 3 lines. Form-level errors sit above the primary action as a seal-red error icon plus text.

### Rows
Ink `body-large` title (500 for rows you tap), soft ink `body-small` subtitle, `title-medium` amount on the right, a soft-ink chevron when the row opens something. Divided by `night-rule` hairlines.

### Sheets
Bottom sheets take the sidebar's edge: `night-card` fill, 24px top corners, and a 1px rim of `ink` at 16% blended over `night-card` (the same `alphaBlend` as the sidebar) on the left, top and right, none along the bottom. It comes from the theme (`SheetEdge`), so a sheet sets no colour or shape of its own. They have a drag handle, a `headline-small` title and 24px side padding. Buttons stack: the primary full width, a soft text button under it, so labels never get squeezed.

Fields on **Settings sheets** (Nickname, How it works) are filled `night-rule`, not `night-card`.

### Top bar (night screens)
No Material app bar. A module's screens open with a menu button (a 36px `night-card` disc with two paper-white lines, in a 48px target) and the module name (`headline-small`, white); Finance Home puts the month pill ("Oct 2026 ▾") on the right, Fitness today's date pill. The button, or a swipe in from the left edge, opens the **module sidebar**: `night-card`, 88% of the width, over a scrim, with a lighter line down its right edge. It holds "viOS", Finance and Fitness (the open one's row filled, its tile in the module colour: azure for Finance, recording red for Fitness), dimmed Coming soon rows that don't tap (Email, Contacts, Vault), then the Settings gear. It slides in; under reduced motion it fades. Inner screens: a back arrow on the left and the pill in the middle.

### Month switcher (finance, shipped Dec 2026)
One viewed month, shared by Home and Budget; a restart returns to the current month.
- **Sheet:** the pill opens "Choose a month": newest first, three rows showing and the rest a scroll away, back to the first month with a budget or an entry, never ahead. The current month says "This month". The viewed row is filled `night-rule`, bold, with a teal check. The pill's arrow points up while the sheet is open.
- **Picking:** the tapped row fills and takes the check, with a selection haptic, and the sheet closes after `Motion.picked`. The page slides 32px and fades in over `Motion.monthTurn` once the month has loaded: from the left for an older month, from the right for a newer one. Under reduced motion it only fades.
- **Past month:** the pill stays paper white. Under the header a `night-card` row says "Past month" with "Back to October ›", which does the same slide and haptic. Copy reads as closed: "Unspent", "16 in September", "unpaid".
- **Edits:** a past month's budget changes that month only ("September only" on the category sheet). A new entry starts on that month's last day.

### Finance tabs (shipped Oct 2026)
A Material navigation bar along the bottom of finance: **Home · Budget · Analytics · Split**. `night-ground` with a 1px `night-rule` line on top; the open tab's icon sits in a `night-rule` pill with a white `label-medium` 700 label, the others soft ink. Each tab keeps its place while another is open; tapping the open tab goes back to its start; system back on any other tab goes Home first. New entry and the steps of a split open full screen over the bar; Entry is a sheet over whatever opened it. The items sit close together in the middle (the bar is at most 336dp wide, `CompactNav`), in Finance and Fitness alike. The menu button and "Finance" (`ModuleTitle`) head Home, Analytics and Split.

### Home (finance, shipped Oct 2026)
Klarna layout on black, top to bottom: the top bar; the **header** (below); then the **spend line** edge to edge: what went to expenses each day this month, scaled so the plan per day sits halfway up, the days still to come left empty on the right. Today drops off the end while nothing is logged yet. Pressing or dragging on it shows that day ("Tue, Nov 3 · $42.10") in `night-note` over a soft-ink rule and an ink dot, until the finger lifts. Screen readers hear "$577.46 spent this month, against $25.00 a day". Then a sideways row of 148px cards ("All transactions" first, then each expense category with a 40px colour tile, a name, a line or two and a 3px bar; over ones first, see Over tiles); after a 1px `night-rule` divider with 17px either side, one card each for Bills, Savings, Debt and Income ("$1,240.00 of $1,600.00 paid", a bar toward the plan); then "Recent".
- **Header:** the expense category to watch: the one over by the most dollars, or with none over the one closest to its limit. Its name in `body-large` 600 with a chevron ("Eating out ended" on a past month when over), then "$90.00 over" (seal red) or "85% used" in `display-total`, then one line in `night-note` that may wrap: "$214.50 over overall" (seal red), "$310.00 left overall" or "$310.00 unspent" (a past month), followed this month only by " · 9 days to go". Other over categories show on the tiles and in the breakdown. With nothing spent on expenses it's only "Left to spend", the total and the days. The whole header is one button that opens the breakdown.
- **Breakdown sheet:** "Expense categories", one ruled row each, over ones first by dollars over, then by share used: name, "$90.00 over" or "$82.00 left", a 6px bar and "$290.00 of $200.00". Rows don't open anything.
- **Over tiles:** over expense categories lead the card row, the rest keep plan order. An over card has a 1px seal-red edge (the picked one keeps the 2px outline), "$X over" in `title-medium` seal red and a full seal-red bar.
- **Past the plan:** bills that go past their plan read "$X over" in seal red; savings, debt and income that go past it read "$X extra" in teal, because paying or saving more is good news. The bars on these four cards are always teal.
- **On the phone:** lines in `body-small` under the header, above the due card (24px sides, 12px above, 8px between), each only when it applies and fading over `Motion.fast`: "Offline. Showing this month as last loaded." (a past month by name), "2 entries are on this phone and send when you're online.", and in seal red "1 entry couldn't be sent. Open it to fix it." The counts cover every month. With no budget yet they sit above that message.
- **Row marks:** such an entry's row starts its second line with a 13px clock and "Waiting" in soft ink, or a seal-red error icon and "Not sent" (500), then " · " and the usual details. An entry gets the mark and the count only once a try fails, 3 seconds pass, or the app restarts with it still there, so one that sends at once shows neither. Once sent, the marks go and nothing is announced.
- **Group filter:** tapping a group card titles Recent with the group ("Bills · $522.99 paid this month · 1 still due") and lists what's still due first: an outlined tile in the group colour, "Not paid yet" (or "$X of $Y paid"), and "$X due" in soft ink. Paid entries follow. The + then starts on the first one still due.
- **The +** logs a new entry.
- **No budget yet:** a `headline-medium` line, a soft explanation and a "Set up budget" button.
- **Rows open and swipe:** tapping a Recent row, or swiping it right, opens its **Entry** sheet. Swiping it left uncovers a 96px seal-red tile (14px, ground-coloured trash) and deletes it, with a medium haptic as the drag passes the point of no return. Every delete (swipe or the entry's trash) is instant: the row and the totals change at once, and an ink snackbar says "Deleted $6.75 · Blue Bottle Coffee" with **Undo** for 5 seconds (until dismissed when TalkBack is on). A delete that fails puts the row back and says so. Screen readers get Delete as a custom action on the row.

### Budget (shipped Oct 2026)
It's the Budget tab: the overview has no back button, system back asks about unsaved changes and then goes Home, and a save stays put with an ink snackbar "Budget saved."
- **Overview:** the month pill (see Month switcher), centred. A 280px donut of income by group with "Left to assign" (or seal-red "Over-planned"), the amount and "of $income" in the hole. Below, one row per group (Income first): a 12px colour key, the name, "39% of income", the total and a chevron. Footer: a `body-small` note on what saving does, then "Save budget" / "Save 3 changes" (disabled with nothing to save).
- **Group screen:** the group name in `headline-large` with Reorder beside it, its share of income, a donut of its categories with the total in the hole, the category rows (due day as the subtitle for bills and debt), and "Add to Bills". The action becomes "Done". Tapping a row opens a sheet, after Klarna's "Set a budget": the category name centred in `headline-small`; the monthly amount big and centred in `display-total` white with a pencil that puts the cursor in it; "Each month, from October" (or "September only" on a past month) in `night-note`; then Name as a hairline row (label left in soft ink, value typed on the right); for bills and debt, an **Every month** switch row whose Due day row opens under it over `Motion.medium` when it's on, with "Pick a day from 1 to 31." in seal red if it's left empty (a past month has just the Due day row, which can stay empty); for expenses only, an **Icon** disclosure row (see below); Save in ink and an outlined "Remove from budget" stacked under it. No close button: swipe it down or tap outside. The pencil hides while the amount is being edited, and entering any field puts the cursor after the last character. The budget and group screens end with the button alone, no note above it.
- **Icon (expenses):** a hairline row with only a soft-ink chevron and "Icon", no ripple. Tapping it turns the chevron down and opens the ten everyday icons under it, five to a row in rounded `night-rule` squares (12px corners, soft-ink glyph, at least 48dp). The chosen one fills with the group colour and a white glyph; tapping it again goes back to Other. Income, savings, bills and debt keep their group's icon and don't show the row. Opening and closing take `Motion.disclosure` both ways: the space grows while each row fades and scales up from 95%, the second row `Motion.disclosureStagger` behind the first; under reduced motion only the fade stays. Screen readers hear "Icon, Food" on the row and each icon's name with its selected state. Shipped Oct 2026.
- **Donut:** 22/240 stroke, a 3px ground gap between slices, slivers drawn as a hairline. Tapping a slice opens its group; the rows do the same for anyone who can't hit a sliver. On a group screen the hole holds only the total (the group name is already the heading). The overview's "of $income" stays on one line and shrinks rather than break inside the amount. One image to screen readers, the hole read after the slices ("Income by group: Savings $200.00, .... Left to assign, $1,500.00, of $2,000.00").
- **Leaving with unsaved edits** (back, or another month picked from either tab) asks "Discard 3 changes?": the one confirmation in the app, because it's the one place work can be lost.

### Analytics
The third finance tab: the menu button and "Finance", no back arrow, no cobalt. One period drives the whole page: headline, chart and list. Nothing else is on it.
- **Period switch:** a `night-card` bar (14px) with **This month · 3 months · 6 months**, fixed above the scroll; the picked segment is `night-rule` (12px). A picked past month renames the first segment to that month. Tapping 3 or 6 months goes back to the current month. Labels wrap between words at large text.
- **Period row:** "October" with a down chevron opens the **Choose a month** sheet (see Month switcher; this month is Analytics's own, so Home and Budget don't move). 3 and 6 months read "May to Oct" and always end with the current month. On the right, two icon buttons, line and bars (44×32 in 48dp targets); line is the default. The choice and the tab are kept while the app is open.
- **Headline:** the total in `display-total` to the whole dollar (shrinks, never truncates), and one `night-note` line. Spending is Expenses, Bills and Debt; Savings isn't in it. This month: "$91 more than this time last month"; a past month: "$179 less than August"; on the 1st: "$1,704 in September". 3 and 6 months: "$1,640 a month on average" over finished months only, or "$1,704 in September" with one. Nothing to compare with, no words.
- **One month, line:** running spend in `spend-line` over the month before, dashed `ink-muted`, each named at its end. The scale starts at the lower first day, not zero, so rent on the 1st doesn't flatten the gap.
- **One month, bars:** spend per week (1–7, 8–14, 15–21, 22–28, 29 on), the month before in grey beside each, with a key. Tapping a week lists its entries.
- **3 and 6 months, line:** a point per month, each with its value; the segment into the month in progress is dashed and its point hollow.
- **3 and 6 months, bars:** a bar per month with its value, a dashed average line over the finished ones, the current month faded with a dashed outline. A month bar or point opens that month in full.
- **List:** **Categories · Places** as Split's tabs (lit cobalt bar), **See all / Show less** on the right when there are more than four. Four rows until then.
- **Category rows:** name, then a 96×4 budget bar (expense categories, one month) or a small bar per month (3 and 6, current outlined), the whole-dollar amount and a chevron. "$86 over" in seal red under the name, only when over.
- **Place rows:** places visited twice or more, most visits first (ties by amount): name, "3 visits", chevron.
- **The entries behind a number:** a week, a category or a place opens a page over the tab (the bar stays): back arrow, the name in `headline-medium`, the exact total in `display-small`, the category's budget bar (one month), "6 entries · October" (a place: "7 visits · May to Oct"), then entries newest first. A single tap opens **Entry**; a delete there offers Home's Undo.
- **Empty:** "Nothing spent this month yet." ("…in September.", "…in these months."), "No repeat visits yet. A place shows up here once you've been twice."
- **States:** skeleton, also while an older month is being read; "Nothing to chart yet. Log an entry and it shows up here."; a seal-red line with **Try again**.

### Ask (Analytics)
Only for accounts that have it. No button while access loads or fails, with nothing logged, or in the first-run tour.
- **Button:** a paper-white **Ask** bottom right over the page; the list leaves room under its last row.
- **Sheet:** on `night-card`: "Back to your chat" once something has been asked, the sample questions as a sideways row of `night-rule` cards (14px, `label-large`), the field filled `night-rule`, then "Questions and matching entries go to Anthropic's Claude to answer. How it works" in `body-small` (the whole line is the tap). It sits above the keyboard and scrolls when text is very large. Sending closes it and opens the chat; a swipe down or a tap outside closes it.
- **Field:** the app's field with a 14px square send button inside, ink once there's something to send. Up to 500 characters.
- **How it works:** a bottom sheet with **Sent to Anthropic**, **Not sent** and **Kept**, "Answers can be wrong. Check the entries." in `night-note`, and **Got it**.
- **Chat:** inside the Analytics tab, the tab bar stays. Back arrow and "Ask"; system back returns to the charts, as does tapping the open tab. Questions are `night-rule` bubbles on the right (85% wide at most), answers plain ink text. While looking: "Looking through your entries" over skeleton blocks. The newest question scrolls to the top.
- **Results:** ruled rows, five then "Show all 7" / "Show less". An entry row is the place (or category), the date and, with no place, the note, plus the matched receipt item when one was found; a tap opens **Entry**, and a delete there offers Home's Undo. A split that was never logged reads "your share of $96.00 · Split only", names the matched item in `night-note` ("Receipt item: Grilled fish") and opens its group. Weak matches sit under "Closest matches".
- **Problems:** offline and failed are a seal-red line over the field with the question still typed; the daily and monthly limits are a soft-ink line. Access turned off takes the box and chat away and leaves the charts.
- Chats live in memory only: closing the app or signing out drops them.

### New entry (shipped Oct 2026)
Family-style: the amount being typed in `display-entry` is the only thing on the screen, over a keypad, with the category, date and note as chips; the category grid swaps in for the keypad. The category card is the screen's cobalt card, its Change pill in `light-deep`.

### Entry (a sheet since Jan 2027)
A bottom sheet over the screen it was opened from (Home, Analytics's entries, Ask's results, Repeating entries), as tall as its content and no taller than the screen; past that it scrolls, and it lifts above the keyboard. The sheet edge and drag handle as on every sheet, sliding up over `Motion.medium` and down over `Motion.fast` (under reduced motion it only fades). Screen readers hear "Entry". Header: the category's 48px tile (12px); the location in `body-large` 600 (wraps; left out when there is none, so the category never shows twice) over the category as a pill (`night-rule`, 24px round tile, name, chevron, 48px target) that opens every category in a sheet; the seal-red trash top right (the one red icon, because it deletes). Where large text would break a word beside the tile, the location and pill move under it, full width. Under it the amount in `display-small` ink, left aligned, with the pencil right after it (its space is kept while the pencil hides during editing; the amount shrinks rather than truncate). Then Date, Location, Note and Every month as `night-rule` hairline rows straight on the sheet, no card, at least 48px: soft icon, label left, value right (the value moves under the label at large text; empty values read "Add a location" in muted ink). Then the wallet line, the phone status and "Changes save as you make them" in soft `body-small`. The category, location and note sheets open over it and return to it.

Every change saves as it's made, and swiping down, tapping outside and system back all save an amount still being typed. A save that fails puts the old value back and shows a seal-red error line that opens in `Motion.fast`; with the sheet already gone, a snackbar on the screen underneath says so. An empty amount goes back with "Enter an amount like 18.40, up to $99,999.99." Closing on an unreadable or over-limit one says the same in a snackbar underneath; an empty one closes quietly. Turning Every month off shows "Stopped repeating. Past entries stay." with Undo inside the sheet for 5 seconds (until closed when TalkBack is on); if the sheet closes first it moves to the screen underneath. The trash closes the sheet and that screen deletes the entry: no confirmation, its Undo covers it. While the trash waits for Every month to save, the sheet answers nothing, swipes included. An entry still on the phone has a centred status line above the foot line: a 13px clock and "Waiting. Sends when you're online." in soft `body-small`, or, if refused, an 18px error icon and "Not sent. Change its category or amount to try again." in seal-red `body-medium`. The line goes if it sends while open. An entry that was on the phone when opened has no Every month row.

### Split a bill (shipped Oct 2026)
Bill math only: nothing is saved but the user's own share, if they log it.
- **Split tab:** "Split a bill" in `headline-large`, Open and Settled as underlined tabs (`label-large` 600, the lit cobalt bar under the picked one), the groups on a card that fades in rising 6px on each switch with New group last, and a + button bottom-right (as on Home) that opens an "Add a bill" sheet with Scan receipt, Choose a photo and Type it in as icon rows (40px `night-rule` tile, title, one-line note). A bill always starts by item; **Split evenly** is a text button on the items step, under Next, and works before any item is typed. Back from Evenly returns to the items untouched.
- **Groups (Nov 2026):** A group leads with the user's net amount and who pays whom; tap a row for that person's bills. Add a bill is the one action while it's open, with Mark settled as a text button under it; once settled, Share totals takes that place. A group with no bills shows no amount, just "No bills yet." "4 bills" opens the list, each bill saying what it did to the user (teal "you lent", ink "you owe"); a bill's sheet has Edit bill and Delete bill (with Undo). Add a bill asks who's on it and who paid, then skips Who's splitting? Settled groups sit under the Settled tab, read-only, until Reopen group. A ⋮ menu across from back holds Share totals (once there are bills), Edit and Delete (seal red); on a settled group it holds only Delete. New group and Edit group are one form: the name is a labelled field, then people as face rows (Me first, an ✕ on each while there's more than one). Someone on a bill can't be removed until they're off it. Delete in the menu asks first in a bottom sheet (a seal-red Delete group, Cancel under it). Open groups on the Split tab swipe as Home's rows do: right to edit, left to delete with Undo, the delete itself waiting until Undo has passed; settled ones only swipe left. "You owe" stays ink: seal red is for over-limit and errors.
- **Steps** (`SplitPage`): back on the left, a short live status on the right ("Reading the receipt…", or the total), a `headline-medium` title and a `night-note` line that scroll with the content, and the step's button pinned at the bottom (`SplitFooter`, never more than 45% of the screen; past that it scrolls).
- **Who's splitting?** A count from 2 to 30 with 56px − and + buttons, then a name per person on fields with their face. Me is first and fixed. Blank names read Person 2, Person 3…
- **While a receipt is read**: Who's splitting? keeps you busy, with "Add who's here while it reads" over a Next that fills with a soft ink wash toward nine tenths over `Motion.scanEstimate` and reads "Reading the receipt…"; when the read lands it becomes "Next: check the 6 items" and the status says "6 items read". Going ahead early shows the read happening: a small ink receipt with an azure line moving over it (`Motion.scanLine`), "Reading your receipt", a seconds count from 2s, placeholder rows and **Type it in instead**. The items then fade in one after another (`Motion.stagger`). Reduced motion keeps the line and bar still.
- **Faces:** 40px circles with the shortest initials that tell people apart (Anna An, Alex Al, Dan and Dave Dan and Dav, up to three letters; when those match, the first letter of each word, so Vic T and Vic B are VT and VB; a blank name shows its number; Chris and Christine fall back to C2, C3). Me is ink; the rest take azure, steel, bills orange and iris in turn, each with the label colour that stays readable on it. Off, a face is a `night-card` circle with soft-ink initials.
- **Check the scan / type it in:** the items as hairline rows that sink and darken when pressed like transaction rows (tap to change or remove in a sheet; swipe left to remove, with Undo), "Add another item", then subtotal, tax (tap to change), the tip and the total. A scan takes printed discounts off the items it read and says how much came off. After a scan, a teal line says the items and tax match the receipt, or a seal-red line says by how much they don't. With no items, the first one is typed straight on the screen. A scan that fails says why in seal red and lands here.
- **Who had what:** each item with a row of faces. Tap a face, or press one and slide sideways: every face passed takes the first one's new state (a selection click each). Shared items say "$4.25 each". Everyone's running total sits above the button; with items left the button stays tappable in `night-rule` ("1 item left · Fries") and jumps to the first one, lighting it in `night-card` for a moment. From 7 people a row shows the faces already on it and a "Who?" pill that opens a sheet of named chips two across, which slide any way.
- **Who owes what:** the total owed in `display-total`, a `night-note` line on the bill, then a card of people (the user last as "Your share"): face, name, "2 items · tax $1.32 · tip $1.15", amount; tap to open their items. **Share totals** sends a picture of the split (drawn off screen at a fixed text size, 3×) through the Android share sheet with the totals as text too; **Add my $X to expenses** opens New entry filled in (amount, the place as location, "My share of $X, split N ways"), and saving goes Home.
- **Tip:** a disclosure like an expense's icon row: "› Tip  None" closed; tapped, the chevron turns and a row of five `night-rule` tiles opens under it (None, 15%, 18%, 20% with what each comes to, and $ Amount), the pick filled with ink. Picking one closes it. No tip until one is picked; a tip printed on a scanned receipt fills it in.
- **Pencils:** anything with an edit pencil (the place, tax, the bill, an unnamed person) hides its pencil while its sheet is open, as on an entry.
- **Evenly:** "Each person pays" and the amount; a card with the bill (tap to type it, or filled by a scan), the tip and a people stepper; **Next: who owes what**. That screen lists everyone at the same amount (the user last, covering the odd cent); tap someone to name them in a sheet, and an unnamed person reads "Person 4" in muted ink with "Tap to add a name". Share totals and Add my $X live there.
- **Copy:** state amounts and names, not the method. No "split evenly", "tip split evenly" or tip percentages in notes or on the shared image.
- **Math:** whole cents; items split between their people, tax by each person's share of the items, tip evenly; leftover cents go to the largest remainders so shares add up to the bill exactly.
- **Scanning:** Claude Haiku reads the photo in the `scan-receipt` edge function, only for a signed-in user; the key lives in the function's secrets. Until it's set up, a scan says "Scanning isn't set up yet. Type the items in instead."
- **Names and amounts** in rows use `NameAndAmount`: the amount moves under the name when it would take more than half the row.

### Fitness (Nov 2026)
Lifting first; runs join later. Plain black. There are no day types: the user names each workout ("Back and biceps") before it starts.
- **Bottom bar:** Activities · Record · Progress, styled like Finance's (icons only, the open tab recording red, the rest muted). Record isn't a tab: a ring with a dot, grey while idle and the dot red while a workout is open; it opens Record, or the open workout.
- **Activities:** the menu button and "Fitness"; a **Resume** card (`night-card`, "Resume Back day", a red dot and "Recording · 3 sets so far", an ✕ that asks before discarding) while a workout is open; **This week** as seven 36px circles Monday to Sunday (a trained day is a solid disc in its workout's colour with the date inside in `night-ground`, the first workout's if there were several; today has a 1.5px paper-white ring just outside its disc, or around the circle when untrained; days to come a 1px `night-rule` outline; other past days only the date in soft ink) with "2 days · 2h 4m"; then workouts newest first, grouped under a day label (`TODAY`, `YESTERDAY`, then `MON 23 NOV`, as `SectionLabel`). Each workout is a row of at least 64px, divided by `night-rule` hairlines (none above a day's first row): a 40px tile in the workout's colour (12px corners, a 20px dumbbell in `night-ground`), the name in `body-large` 500 ink (wrapping), "12:10 pm · 1h 4m · 27 sets" in soft ink `body-small`, and a soft-ink chevron. No exercises on the list. Tapping a row opens it. Finished workouts not uploaded yet are listed in one soft line.
- **A past workout:** back, a 48px tile in the workout's colour (14px corners, a 24px dumbbell) beside the name in `headline-medium` (long names wrap beside it), "Mon 16 Nov · 6:10 – 7:22 pm", Time / Sets / Exercises, then each exercise as a closed row of at least 56px: the name in `body-large` 600, "4 sets" in soft ink and a chevron. Tapping a row opens **a row per set** under it, under a "SET   LBS × REPS" caption: "1   140 × 10" (a set line, below; bodyweight reads "Body weight × 10") and turns the chevron; tapping again closes it. It opens and closes like Budget's icon row (`Motion.disclosure`, `Motion.disclosureStagger`; reduced motion keeps the fade) and reads to screen readers as a button with its expanded state. Last, **Repeat this workout**.
- **Record:** "What are you training?" in `headline-large` over one field. Past workouts (the latest under each name, most recent first) are a two-column grid of cards to repeat; typing filters them. A card has the workout's colour tile (12px corners), the name in `title-medium` (wrapping), "Today" to "13 days ago" then the date, and "6 exercises" in soft `body-small`, over a 14px `night-card`. One body figure sits at its top right, 78px tall, lit by what the workout trains: each muscle group in its own workout colour, helper muscles in the dimmer `workoutTint`, the rest grey, and an all-grey figure when no exercise is matched. When muscles are lit on both sides, the figure cross-fades between front and back (`Motion.bodyTurn`, 8s: each side held about 3.5s, a `Motion.monthTurn` fade with `Motion.easeInOut`, cards offset by `Motion.stagger`); under reduced motion it holds the side with more main muscles. A new name offers "Start “Back day”" (an empty workout); a name that's been used puts "Repeat Back and biceps" first and "Start “…” empty" under it.
- **Progress:** the menu button and "Fitness"; the month with ‹ ›, Days trained / This week / Time; a calendar with trained days as solid discs in that day's workout colour (the date inside stays `night-ground`; today ringed, days to come a muted outline); **Past 12 weeks** as one bar per week of days trained (0–7, gridlines at 3.5 and 7, this week by default), each bar one block per trained day in that day's workout colour, stacked in slot order with 2px ground gaps and only the top block rounded (4px); the picked week is full colour and the others dimmed to 80% (any lower and the blocks fall under 3:1 against the ground). The whole chart takes the touch: tap a week or slide across them. Tapping a bar names it ("Week of Nov 9: 3 days"). Under the month labels a wrapping **key** lists the workouts in those 12 weeks, in slot order: a 10px swatch (3px corners) and the name in soft ink `label-medium`. A bar's spoken label adds its workouts, and the calendar's and This week's spoken labels name the workout on each trained day.
- **Logging a workout** rises over Activities. A repeated workout opens on its exercises, in order, each ready with the weight and reps of its last set; a fresh one opens on "No exercises yet" and **Add exercise**. Top: a down arrow (leave, the workout stays open), the name in `title-large` with a red dot and "Recording · 24 min", and an outlined **Finish**. Then previous and next arrows around one bar per exercise (ink for this one, muted once it has sets, `night-rule` otherwise) and "2 of 6"; tapping the bars shows the whole workout. The exercise name in `headline-medium` with an **Add exercise** pill; **Last time** (one line, then the latest three sessions under a "DATE   LBS × REPS" caption, one line per weight); **Today** (a "SET   LBS × REPS" caption, then a set line per set with a teal tick, last time's next sets greyed under them). Under the thumb: a weight stepper (−/+ 2.5, tap the number for a pad) and a reps stepper (−/+ 1) on `night-card`, then the one action, "Log set 3". Tapping a set loads it into the steppers ("Save set 1") with a seal-red delete beside it. With big text or a short screen the controls scroll with the exercise instead of pinning.
- **Sets read as numbers.** Weight and reps are said once in a "LBS × REPS" caption, then every set is only numbers: a **set line** is "130 × 10" in sans 600, 22px, tabular, the × soft ("Body weight × 10" for bodyweight). Sets in a row at the same weight share a line ("120 × 12 · 130 × 10, 10 · 132.5 × 8"), so a workout that changed weight reads as one line per weight. Screen readers hear the full words ("Set 2, 130 pounds, 10 reps").
- **The workout so far:** each exercise with its sets in a lifter's notes style ("72.5 / 12 12 11", or "185×12  187.5×10" when the weight changed) and a teal tick once started; one not started yet reads "Last time 72.5 / 12 12 11" in muted ink with no tick. A ⋮ for Swap or Remove, and Add exercise.
- **Finish** shows the name and day, the set count in `display-total`, "4 exercises · 52 min" in `night-note`, each exercise with a row per set, and **Save workout**. Nothing to pick. Exercises with no sets are left out; a workout with none just closes.
- **Exercises** are names, variation included ("Iso cable rear delts" is its own exercise). The picker searches them, most recent first, and offers to add what was typed.
- **Saving:** the open workout is kept on the phone after every change and survives the app closing. A finished one is kept until it uploads; offline, the last loaded history stands in.

### Settings (Dec 2026)
Grouped cards on night: a profile card (avatar, nickname, email, down chevron) opening a Nickname sheet; App, Finance, About and Account as one `night-card` per section under a `SectionLabel`. Open on opens in place as two radio rows under its row (picked row `night-rule`, teal radio, `Motion.disclosure`); no sheet. The Version row is plain text, never tappable.

### Loading (shipped Oct 2026)
No spinners for a screen's data; spinners stay only inside a saving button. While data loads, the screen shows a **skeleton**: `night-card` blocks where each piece will land, sized from the same text roles and the same paddings, so nothing jumps when the data arrives. Bars have fixed widths that grow with the font-size setting like text does, capped at the space they have, so they don't stretch on a wide or unfolded screen. Retrying after a load error shows the skeleton again, so the tap visibly does something. If a skeleton is still up after 5 seconds (`Motion.stillLoading`), a snackbar says "Still loading. Check your connection." with **Try again**; it stays until the data lands or you tap it, and a retry starts the 5 seconds over. Home and New entry don't wait on a lost connection when the month is kept on the phone: a load that can't reach the server shows the month as last loaded, and so does a first load since the app started that has no answer after 4 seconds. Blocks inside a card are `night-rule` on a `night-card` shell. Anything that doesn't need the data stays live: the top bar on Home and Budget, and on New entry the amount and keypad (only the category card waits; Save stays off until it's there). One soft `ink` band (18% at its peak, 220px wide) sweeps across every block at once (`Skeleton`, `Motion.shimmer`); under reduced motion the blocks fade between 100% and 50% instead (`Motion.pulse`). Screen readers hear one line ("Loading this month") instead of the blocks. The skeleton fades out in `Motion.exit` while the content fades in over `Motion.fast`.

### Login
Light status-bar icons on `night-ground`. From the top: a 56px gap, the 88px wordmark in paper white, a short soft-ink tagline. In the thumb zone: two caps-labelled fields (`label-medium` bold, 1.4px tracking, visual only; the field carries the name for screen readers), then the paper-white Sign in button with a `night-ground` label left and an arrow right.

### App icon (black, Dec 2026)
A Playfair Display ExtraBold Italic "v" in paper white on flat `night-ground`. The glyph is 0.74 of the visible icon, centred on its box. Android adaptive icon (vector foreground, flat `night-ground` background, the same "v" as the themed-icon monochrome layer) plus legacy PNGs with 22% corners.

### Motion
Shared tokens only (`Motion`): strong ease-out (0.23, 1, 0.32, 1) for entering and presses, strong ease-in-out (0.77, 0, 0.175, 1) for movement on screen; 120ms exit, 140ms press, 180ms fast, 250ms medium, 300ms enter, 50ms stagger; 16s drift for the lights on cobalt (out and back, ease-in-out, ambient, held still under reduced motion); for a section opening in place (the Icon row), 350ms disclosure the same both ways with a 100ms row stagger, slower than the rest by the owner's choice; for loading skeletons only, 1800ms shimmer (the band crosses at a steady speed in the first 80%, then rests; easing it makes it dash across the middle and read as still) and 1200ms pulse; 8s for a Repeat card's body turning front to back, each side held and the fade 450ms. Routes cross-fade (full-screen sheets rise 8%; the Entry sheet slides up). Under the OS reduced-motion setting, fades stay and all movement is dropped.

## Do's and don'ts

### Do
- **Do** put every data screen on night: `AppTheme.night()` for Finance (at most one cobalt surface, a card), `AppTheme.fitness()` for Fitness (no cobalt, no blue).
- **Do** give each screen one primary action in paper white; make everything else a pill, row, outlined or text button.
- **Do** set titles in Playfair Display and every figure in Geist with tabular digits.
- **Do** use theme text roles, never fixed sizes, and check 320dp at 200% text.
- **Do** shrink or move amounts rather than truncate them.
- **Do** use the shared `Motion` tokens and drop movement under reduced motion.
- **Do** say what happened and what to do in errors; never show raw server text.
- **Do** read names, currency and defaults from the signed-in user's data; never hard-code the owner's.

### Don't
- **Don't** add shadows, elevated grey cards or a light/dark switch.
- **Don't** use teal or seal red for decoration, or identity colours for meaning.
- **Don't** use cobalt for text, icons or outlines; it's a fill only.
- **Don't** use pure white; paper white is the one white.
- **Don't** add another shape beside 14px corners, pills and the sidebar's 24px edge (bottom sheets share it).
- **Don't** set numbers in the serif.
