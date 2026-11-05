---
name: viOS
description: A personal life tracker on night screens. Near-black indigo under a coloured glow for anything that holds data, a white sheet for login.
colors:
  night-ground: "#120C26"
  night-card: "#1E1640"
  night-rule: "#2C2152"
  night-note: "#C9B8FF"
  glow-violet: "#8A5CF6"
  glow-blue: "#3B6BEB"
  glow-pink: "#D46BCF"
  glow-deep: "#5B3FD9"
  chart-savings: "#3987E5"
  chart-bills: "#C98500"
  chart-debt: "#D55181"
  ink: "#F4F1FF"
  ink-soft: "#B9B2D6"
  ink-muted: "#9A91C2"
  outline: "#7A6EB5"
  gold: "#F2C66D"
  seal: "#FF97A0"
  teal: "#7FD6C9"
  indigo: "#231942"
  sheet: "#FFFFFF"
  sheet-ground: "#E9ECF4"
  sheet-rule: "#DDE1EC"
  sheet-outline: "#8C86A8"
  sheet-ink-soft: "#5E5880"
  sheet-ink-muted: "#66617F"
  sheet-seal: "#B92D37"
  sheet-teal: "#1B6F63"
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

**Creative North Star: "Night, with a glow"**

viOS is one person's tracker for money first, then gym, runs and the rest of the day. Every screen that holds data is a **night screen**: near-black indigo with a soft violet, blue and pink glow across the very top, the one colourful moment on the page. Content sits on it as quiet cards and hairline-ruled rows. **Login** is the one exception: a plain white sheet. The owner picked the night direction on 24 Oct 2026, inspired by Partiful's home and Klarna's payments screen; it replaced an earlier indigo-and-paper idea.

The page is quiet and typographic. Playfair Display carries the wordmark, screen titles and section heads; Geist carries reading text, controls and every number, with tabular digits so amounts line up. Colour is spent sparingly: ink and lavender greys do most of the work, teal means income or good news, seal red means over-limit or error, and the glow and chart colours are identity, never signals.

Density is phone-first and thumb-led: 24px side margins, the main action bottom right or in the bottom third, the headline number left open above. Depth is tonal, never shadowed.

**Key characteristics:**
- Night screens (`AppTheme.night()`) for anything with data; a white sheet (`AppTheme.paper()`) for login. Applied per route in `app_router.dart`. Neither follows the system light/dark setting.
- A big number up top, one plain-language line under it, then cards and rows.
- Serif for titles, sans for reading and every figure; tabular digits.
- One primary action per screen, in ink (light) on night.
- Two shapes: 14px rounded corners for cards, buttons and sheets; full pills for the month and tool pills.
- Short, strong ease-out motion that drops movement (keeps fades) under reduced motion.

## Colors

A cool blue-violet family on near-black, two signals, and a separate set of identity colours.

### Night (every data screen)
- **Night Ground** (`night-ground` #120C26): the scaffold.
- **Night Card** (`night-card` #1E1640): cards, tiles, pills, sheets, fields, menu rows; anything lifted off the ground.
- **Night Rule** (`night-rule` #2C2152): hairlines between rows, progress tracks, the lifted "All transactions" card, the unassigned donut slice.
- **Night Note** (`night-note` #C9B8FF): the one plain-language line under a headline number.
- **Ink** (`ink` #F4F1FF): text, titles, icons, and the primary action's fill (with a `night-ground` label). Headline numbers on the glow use pure white.
- **Soft Ink** (`ink-soft` #B9B2D6): subtitles, small text, idle icons, chevrons.
- **Muted Ink** (`ink-muted` #9A91C2): hints and disabled text only.
- **Outline** (`outline` #7A6EB5): resting field underlines and outlined-button borders.

### The glow
Violet `#8A5CF6`, blue `#3B6BEB`, pink `#D46BCF` and deep violet `#5B3FD9`, drawn as radial gradients behind the status bar and melting into the ground by about 300px (`GlowBackdrop`). It stays put while content scrolls over it.

### Signals
- **Teal** (`teal` #7FD6C9): income, positive change, and "on" states (switches, checkboxes, today's date).
- **Seal Red** (`seal` #FF97A0): over-limit and errors only. Over-budget totals, error text, the inline error row.
- **Gold** (`gold` #F2C66D): an accent only. The text cursor, selection handles and the 30% selection wash. Never a button fill.

### Identity colours
- **Category tiles** (home): expense categories take the glow colours in order (violet, pink, blue, deep, then outline lavender); income uses dark teal `#1B6F63`; bills, savings and debt take their group's chart colour (below), so a bill looks the same on Home and in the budget donut.
- **Chart colours** (`ChartColors`, budget only): savings `#3987E5`, bills `#C98500`, expenses violet `#8A5CF6`, debt `#D55181`; unassigned `night-rule`; empty track `night-card`. Picked with the dataviz validator so neighbouring slices stay apart for colour-blind eyes on `night-ground`. A group's categories are lighter shades of its colour.

### Login sheet
The paper theme, used only by login: white sheet (`sheet`), the brand indigo (`indigo` #231942) as ink, the Sign in button and the tile, soft and muted ink (`sheet-ink-soft` #5E5880, `sheet-ink-muted` #66617F), and darker signals so they read on white (`sheet-seal` #B92D37, `sheet-teal` #1B6F63).

Night is also the app's default theme, so new screens (settings included) start as night screens unless decided otherwise.

### Named rules
**The One Action Rule.** One primary action per screen: the ink FAB or a full-width ink button on night (indigo on the login sheet). Everything else is a pill, an outlined or text button, or a row.

**The Signal Rule.** Teal means positive, seal red means over-limit or error. Neither is decoration, and identity colours (tiles, glow, chart) never stand in for them.

**The Gold Rule.** Gold is the cursor and selection, nothing else.

## Typography

**Display font:** Playfair Display (static instances, weights 700 and 800)
**Body font:** Geist (static instances, 400, 500, 600, 700; tabular digits switched on in the theme)

**Character:** a high-contrast serif gives titles an editorial voice; Geist keeps entry and numbers crisp and tight. Chosen by the owner on 24 Oct 2026. Sizes stay on the Material 3 scale (scaled by the system font-size setting); only family, weight, tracking and colour are customised.

### Hierarchy
- **Display, total** (sans 700, 57px, -1.5px): the headline number on Home. Shrinks to fit rather than truncate.
- **Display, entry** (sans 700, 76px, -2px): the amount being typed on New entry, the only thing on that screen. Shrinks to fit.
- **Display, wordmark** (serif 800, 88px, -4px): "viOS" on login. Scales down rather than clip.
- **Display, small** (sans 700, 36px): secondary totals.
- **Headline** (serif 800, 32/28/24px): screen and group titles ("Bills"), section heads ("Recent"); `headline-small` is the "Finance ▾" module title and sheet titles.
- **Title, large** (serif 600, 22px): empty-state lines.
- **Title, medium** (sans 700, 16px): button labels, card names, row amounts.
- **Body** (sans 400, 16/14/12px): row titles, field text, messages; `body-small` in soft ink for subtitles and notes.
- **Label** (sans 500, 14/12/11px): pills, menu rows, the month pill (600), small labels.

### Named rules
**Serif heads, sans figures.** Serif for the wordmark, titles and section heads. Every number and control is sans, so figures stay tabular and align.

**Use the system scale.** Never hard-code font sizes on screens; pick a theme role so text follows the owner's font-size setting.

## Layout

Single column. 24px side margins inside the safe area. Vertical rhythm steps through 8, 12, 16, 20, 24 and 32px. Rows are at least 48px tall (64px for rows you tap into); touch targets are at least 48px.

Never truncate an amount: shrink it to fit, or move it under its label at large text. Long names wrap. At 320dp and 200% text nothing overflows; side-by-side items wrap onto a second line instead (the top bar's month drops under "Finance", pill labels wrap).

## Elevation & depth

Flat and tonal. No shadows: things lift by sitting on `night-card` over `night-ground`, and rows are divided by 1px `night-rule` hairlines. Menus and sheets dim what's behind them with a 60% `night-ground` scrim. Snackbars invert to ink on ground.

## Shapes

- **14px** on cards, tiles' outer boxes, buttons, the FAB, bottom sheets, menu rows and the top corners of fields. Category icon tiles use 12px.
- **Pill** (fully rounded) for the month pill and tool pills only.
- Fields are open at the top and close on a single underline (1px at rest, 2px focused).

## Components

### Buttons
- **Primary:** full width, 56px, ink fill with a `night-ground` `title-medium` label. Disabled: `night-rule` fill, muted ink label. Presses scale to 0.97 (140ms, strong ease-out); a saving state cross-fades the label to a 20px spinner.
- **Outlined:** transparent, ink label, 1px outline border.
- **Text:** ink `label-large`; soft ink for quiet secondary actions (Sign out).
- **FAB:** 56px, ink fill with a ground-coloured +, bottom right. It's the screen's one primary action.

### Pills
- **Month pill:** a dark wash (`night-ground` at 35%) so ink keeps its contrast on the glow; `label-large` 600.
- **Tool pills:** `night-card`, 48px tall, an 18px ink icon and a `label-large` 600 label. Home's Analytics.

### Fields
A `night-card` fill (white on the login sheet) with 14px top corners and an underline: label in soft ink, focused underline 2px ink, gold cursor. Errors turn the underline seal red and put the message under it in seal-red `body-small`, wrapping to 3 lines. Form-level errors sit above the primary action as a seal-red error icon plus text.

### Rows
Ink `body-large` title (500 for rows you tap), soft ink `body-small` subtitle, `title-medium` amount on the right, a soft-ink chevron when the row opens something. Divided by `night-rule` hairlines.

### Sheets
Bottom sheets on `night-card` with a drag handle, a `headline-small` title, 24px side padding. Buttons stack: the primary full width, a soft text button under it, so labels never get squeezed.

### Top bar (night screens)
No Material app bar. Home: "**Finance ▾**" (`headline-small`, white) opens the **Modules** sheet (Finance now; gym, runs and the rest later; sign out at the bottom), and the month pill sits on the right. Inner screens: a back arrow on the left and the month pill in the middle.

### Finance tabs (shipped Oct 2026)
A Material navigation bar along the bottom of finance: **Home · Budget · Split** (Analytics joins later). `night-ground` with a 1px `night-rule` line on top; the open tab's icon sits in a `night-rule` pill with a white `label-medium` 700 label, the others soft ink. Each tab keeps its place while another is open; tapping the open tab goes back to its start; system back on Budget or Split goes Home first. New entry, Entry and the steps of a split open full screen over the bar. "Finance ▾" (`ModuleTitle`) heads Home and Split.

### Home (finance, shipped Oct 2026)
Klarna layout, top to bottom: the top bar; "Left to spend" (or "Over budget"); the big total in `display-total` (seal red when negative); one `night-note` line ("7 days to go. Eat Out is $18.40 over, the rest is on track."); the Analytics pill; a sideways row of 148px cards ("All transactions" first, then each expense category with a 40px colour tile, a name, a line or two and a 3px bar; over-limit is seal-red text and a full seal-red bar); after a 1px `night-rule` divider with 17px either side, one card each for Bills, Savings, Debt and Income ("$1,240.00 of $1,600.00 paid", a bar toward the plan); then "Recent".
- **Past the plan:** bills that go past their plan read "$X over" in seal red with a seal-red bar; savings, debt and income that go past it read "$X extra" in teal, because paying or saving more is good news. Income's progress line and bar are always teal.
- **Group filter:** tapping a group card titles Recent with the group ("Bills · $522.99 paid this month · 1 still due") and lists what's still due first: an outlined tile in the group colour, "Not paid yet" (or "$X of $Y paid"), and "$X due" in soft ink. Paid entries follow. The + then starts on the first one still due.
- **The +** logs a new entry. (Holding it for Split a bill was retired when Split became a tab, Oct 2026.)
- **No budget yet:** a `headline-medium` line, a soft explanation and a "Set up budget" button.
- **Rows open and swipe:** double-tapping a Recent row opens its **Entry** screen (a single tap does nothing, so a stray tap while scrolling never opens one; screen readers open it with their usual activation). Swiping it left uncovers a 96px seal-red tile (14px, ground-coloured trash) and deletes it, with a medium haptic as the drag passes the point of no return. Every delete (swipe or the entry's trash) is instant: the row and the totals change at once, and an ink snackbar says "Deleted $6.75 · Blue Bottle Coffee" with **Undo** for 5 seconds (until dismissed when TalkBack is on). A delete that fails puts the row back and says so. Screen readers get Delete as a custom action on the row.

### Budget (shipped Oct 2026)
Picked as "Budget C" on 25 Oct 2026. It's the Budget tab: the overview has no back button, system back asks about unsaved changes and then goes Home, and a save stays put with an ink snackbar "Budget saved."
- **Overview:** back, then the month pill with previous and next arrows. It shows the current month and earlier, never future months, and never before the earliest month a budget was saved for (read from the data; with nothing saved, only the current month). A 280px donut of income by group with "Left to assign" (or seal-red "Over-planned"), the amount and "of $income" in the hole. Below, one row per group (Income first): a 12px colour key, the name, "39% of income", the total and a chevron. Footer: a `body-small` note on what saving does, then "Save budget" / "Save 3 changes" (disabled with nothing to save).
- **Group screen:** the group name in `headline-large` with Reorder beside it, its share of income, a donut of its categories with the total in the hole, the category rows (due day as the subtitle for bills and debt), and "Add to Bills". The action becomes "Done". Tapping a row opens a sheet, after Klarna's "Set a budget": the category name centred in `headline-small`; the monthly amount big and centred in `display-total` white with a pencil that puts the cursor in it; "Each month, from October" in `night-note`; then Name and Due day as hairline rows (label left in soft ink, value typed on the right); for expenses only, an **Icon** disclosure row (see below); Save in ink and an outlined "Remove from budget" stacked under it. No close button: swipe it down or tap outside. The pencil hides while the amount is being edited, and entering any field puts the cursor after the last character. The budget and group screens end with the button alone, no note above it.
- **Icon (expenses):** a hairline row with only a soft-ink chevron and "Icon", no ripple. Tapping it turns the chevron down and opens the ten everyday icons under it, five to a row in rounded `night-rule` squares (12px corners, soft-ink glyph, at least 48dp). The chosen one fills with the group colour and a white glyph; tapping it again goes back to Other. Income, savings, bills and debt keep their group's icon and don't show the row. Opening and closing take `Motion.disclosure` both ways: the space grows while each row fades and scales up from 95%, the second row `Motion.disclosureStagger` behind the first; under reduced motion only the fade stays. Screen readers hear "Icon, Food" on the row and each icon's name with its selected state. Shipped Oct 2026.
- **Donut:** 22/240 stroke, a 3px ground gap between slices, slivers drawn as a hairline. Tapping a slice opens its group; the rows do the same for anyone who can't hit a sliver. On a group screen the hole holds only the total (the group name is already the heading). The overview's "of $income" stays on one line and shrinks rather than break inside the amount. One image to screen readers, the hole read after the slices ("Income by group: Savings $200.00, .... Left to assign, $1,500.00, of $2,000.00").
- **Leaving with unsaved edits** (back or another month) asks "Discard 3 changes?": the one confirmation in the app, because it's the one place work can be lost.

### New entry (shipped Oct 2026)
Family-style: the amount being typed in `display-entry` is the only thing on the screen, over a keypad, with the category, date and note as chips; the category grid swaps in for the keypad.

### Entry (Oct 2026)
Picked as "Edit D2" on 25 Oct 2026; opened by double-tapping a Home row. A night screen: back arrow left, seal-red trash right (the one red icon, because it deletes). Centred down the page: the category's 56px tile (14px), the location in `body-large` 500 (left out when there is none, so the category never shows twice), the amount in `display-total` white with a pencil to its right that never pushes it off centre (its space is kept while the pencil hides during editing; the amount shrinks rather than truncate), then the category as a pill (`night-rule`, 28px round tile, name, chevron) that opens every category in a sheet. Below, one `night-card` of hairline rows: Date, Location, Note, each with a soft icon, label left and value right (the value moves under the label at large text; empty values read "Add a location" in muted ink). Every change saves as it's made, with "Changes save as you make them" in soft `body-small` at the foot; a save that fails puts the old value back and shows a seal-red error line that opens in `Motion.fast`. An empty amount goes back with "Enter an amount like 18.40, up to $99,999.99." No confirmation for delete: Home's Undo covers it.

### Split a bill (shipped Oct 2026)
Picked as "Split B" on 26 Oct 2026. Bill math only: nothing is saved but the owner's own share, if they log it.
- **Split tab:** "Split a bill" in `headline-large`, Open and Settled as underlined tabs (`label-large` 600, a 2px ink line under the picked one, on a `night-rule` hairline), the groups on a card with New group last, then **Scan receipt** (the one action), with Choose a photo and Type it in as text buttons under it. A bill always starts by item; **Split evenly** is a text button on the items step, under Next, and works before any item is typed. Picked as "Pills D" on 1 Nov 2026. Back from Evenly returns to the items untouched.
- **Groups (Nov 2026):** Picked as "Route A". A group leads with the owner's net amount and who pays whom; tap a row for that person's bills. Add a bill is the one action while it's open, with Mark settled as a text button under it; once settled, Share totals takes that place. A group with no bills shows no amount, just "No bills yet." "4 bills" opens the list, each bill saying what it did to the owner (teal "you lent", ink "you owe"); a bill's sheet has Edit bill and Delete bill (with Undo). Add a bill asks who's on it and who paid, then skips Who's splitting? Settled groups sit under the Settled tab, read-only, until Reopen group. A ⋮ menu across from back holds Share totals (once there are bills), Edit and Delete (seal red), on open groups only. New group and Edit group are one form: the name is a labelled field, then people as face rows (Me first, an ✕ on each while there's more than one). Someone on a bill can't be removed until they're off it. Delete in the menu asks first in a bottom sheet (a seal-red Delete group, Cancel under it). Open groups on the Split tab swipe as Home's rows do: right to edit, left to delete with Undo, the delete itself waiting until Undo has passed; settled ones don't swipe. "You owe" stays ink: seal red is for over-limit and errors.
- **Steps** (`SplitPage`): back on the left, a short live status on the right ("Reading the receipt…", or the total), a `headline-medium` title and a `night-note` line that scroll with the content, and the step's button pinned at the bottom (`SplitFooter`, never more than 45% of the screen; past that it scrolls).
- **Who's splitting?** A count from 2 to 30 with 56px − and + buttons, then a name per person on fields with their face. Me is first and fixed. Blank names read Person 2, Person 3…
- **While a receipt is read** (picked as "Wait B, with A behind it" on 26 Oct 2026): Who's splitting? keeps you busy, with "Add who's here while it reads" over a Next that fills with a soft ink wash toward nine tenths over `Motion.scanEstimate` and reads "Reading the receipt…"; when the read lands it becomes "Next: check the 6 items" and the status says "6 items read". Going ahead early shows the read happening: a small ink receipt with a violet line moving over it (`Motion.scanLine`), "Reading your receipt", a seconds count from 2s, placeholder rows and **Type it in instead**. The items then fade in one after another (`Motion.stagger`). Reduced motion keeps the line and bar still.
- **Faces:** 40px circles with the shortest initials that tell people apart (Anna An, Alex Al, Dan and Dave Dan and Dav, up to three letters; when those match, the first letter of each word, so Vic T and Vic B are VT and VB; a blank name shows its number; Chris and Christine fall back to C2, C3). Me is ink; the rest take pink, blue, bills amber and deep violet in turn, each with the label colour that stays readable on it. Off, a face is a `night-card` circle with soft-ink initials.
- **Check the scan / type it in:** the items as hairline rows that sink and darken when pressed like transaction rows (tap to change or remove in a sheet; swipe left to remove, with Undo), "Add another item", then subtotal, tax (tap to change), the tip and the total. A scan takes printed discounts off the items it read and says how much came off. After a scan, a teal line says the items and tax match the receipt, or a seal-red line says by how much they don't. With no items, the first one is typed straight on the screen. A scan that fails says why in seal red and lands here.
- **Who had what:** each item with a row of faces. Tap a face, or press one and slide sideways: every face passed takes the first one's new state (a selection click each). Shared items say "$4.25 each". Everyone's running total sits above the button; with items left the button stays tappable in `night-rule` ("1 item left · Fries") and jumps to the first one, lighting it in `night-card` for a moment. From 7 people a row shows the faces already on it and a "Who?" pill that opens a sheet of named chips two across, which slide any way.
- **Who owes what:** the total owed in `display-total`, a `night-note` line on the bill, then a card of people (the owner last as "Your share"): face, name, "2 items · tax $1.32 · tip $1.15", amount; tap to open their items. **Share totals** sends a picture of the split (drawn off screen at a fixed text size, 3×) through the Android share sheet with the totals as text too; **Add my $X to expenses** opens New entry filled in (amount, the place as location, "My share of $X, split N ways"), and saving goes Home.
- **Tip:** a disclosure like an expense's icon row: "› Tip  None" closed; tapped, the chevron turns and a row of five `night-rule` tiles opens under it (None, 15%, 18%, 20% with what each comes to, and $ Amount), the pick filled with ink. Picking one closes it. No tip until one is picked; a tip printed on a scanned receipt fills it in.
- **Pencils:** anything with an edit pencil (the place, tax, the bill, an unnamed person) hides its pencil while its sheet is open, as on an entry.
- **Evenly:** "Each person pays" and the amount; a card with the bill (tap to type it, or filled by a scan), the tip and a people stepper; **Next: who owes what**. That screen lists everyone at the same amount (the owner last, covering the odd cent); tap someone to name them in a sheet, and an unnamed person reads "Person 4" in muted ink with "Tap to add a name". Share totals and Add my $X live there.
- **Copy:** state amounts and names, not the method. No "split evenly", "tip split evenly" or tip percentages in notes or on the shared image.
- **Math:** whole cents; items split between their people, tax by each person's share of the items, tip evenly; leftover cents go to the largest remainders so shares add up to the bill exactly.
- **Scanning:** Claude Haiku reads the photo in the `scan-receipt` edge function, only for a signed-in user; the key lives in the function's secrets. Until it's set up, a scan says "Scanning isn't set up yet. Type the items in instead."
- **Names and amounts** in rows use `NameAndAmount`: the amount moves under the name when it would take more than half the row.

### Loading (shipped Oct 2026)
No spinners for a screen's data; spinners stay only inside a saving button. While data loads, the screen shows a **skeleton**: `night-card` blocks where each piece will land, sized from the same text roles and the same paddings, so nothing jumps when the data arrives. Bars have fixed widths that grow with the font-size setting like text does, capped at the space they have, so they don't stretch on a wide or unfolded screen. Retrying after a load error shows the skeleton again, so the tap visibly does something. If a skeleton is still up after 5 seconds (`Motion.stillLoading`), a snackbar says "Still loading. Check your connection." with **Try again**; it stays until the data lands or you tap it, and a retry starts the 5 seconds over. Blocks inside a card are `night-rule` on a `night-card` shell. Anything that doesn't need the data stays live: the top bar on Home and Budget, and on New entry the amount and keypad (only the category card waits; Save stays off until it's there). One soft `ink` band (18% at its peak, 220px wide) sweeps across every block at once (`Skeleton`, `Motion.shimmer`); under reduced motion the blocks fade between 100% and 50% instead (`Motion.pulse`). Screen readers hear one line ("Loading this month") instead of the blocks. The skeleton fades out in `Motion.exit` while the content fades in over `Motion.fast`. Picked as "Load B" on 25 Oct 2026.

### Login
A white sheet in the paper theme with dark status-bar icons. From the top: a 56px indigo tile (14px) with a white forward arrow (decorative); the 88px wordmark; a short soft-ink tagline. In the thumb zone: two caps-labelled fields (`label-medium` bold, 1.4px tracking, visual only; the field carries the name for screen readers), then the indigo Sign in button with its label left and an arrow right.

### App icon (shipped Oct 2026)
A Playfair Display ExtraBold Italic "v" in `ink` on plain brand `indigo`, no glow. The glyph is 0.74 of the visible icon, centred on its box. Android adaptive icon (vector foreground, colour background, the same "v" as the themed-icon monochrome layer) plus legacy PNGs with 22% corners.

### Motion
Shared tokens only (`Motion`): strong ease-out (0.23, 1, 0.32, 1) for entering and presses, strong ease-in-out (0.77, 0, 0.175, 1) for movement on screen; 120ms exit, 140ms press, 180ms fast, 250ms medium, 300ms enter, 50ms stagger; for a section opening in place (the Icon row), 350ms disclosure the same both ways with a 100ms row stagger, slower than the rest by the owner's choice; for loading skeletons only, 1800ms shimmer (the band crosses at a steady speed in the first 80%, then rests; easing it makes it dash across the middle and read as still) and 1200ms pulse. Routes cross-fade (sheets rise 8%). Under the OS reduced-motion setting, fades stay and all movement is dropped.

## Do's and don'ts

### Do
- **Do** put every data screen on night (`AppTheme.night()`), with the glow behind the top.
- **Do** give each screen one primary action in ink; make everything else a pill, row, outlined or text button.
- **Do** set titles in Playfair Display and every figure in Geist with tabular digits.
- **Do** use theme text roles, never fixed sizes, and check 320dp at 200% text.
- **Do** shrink or move amounts rather than truncate them.
- **Do** use the shared `Motion` tokens and drop movement under reduced motion.
- **Do** say what happened and what to do in errors; never show raw server text.

### Don't
- **Don't** add shadows, elevated grey cards or a light/dark switch.
- **Don't** use teal or seal red for decoration, or identity colours for meaning.
- **Don't** fill buttons with gold.
- **Don't** add a third shape beside 14px corners and pills.
- **Don't** set numbers in the serif.
