---
name: viOS
description: A personal life tracker kept like a household ledger: indigo shell screens, kakeibo paper for the ledger screens.
colors:
  ground: "#231942"
  band: "#171030"
  page: "#2C2152"
  rule: "#3A2E66"
  outline: "#7A6EB5"
  ink: "#F4F1FF"
  ink-soft: "#B9B2D6"
  ink-muted: "#9A91C2"
  gold: "#F2C66D"
  black: "#000000"
  seal: "#FF97A0"
  teal: "#7FD6C9"
  paper-ground: "#E9ECF4"
  paper-sheet: "#FFFFFF"
  paper-rule: "#DDE1EC"
  paper-outline: "#8C86A8"
  paper-ink: "#231942"
  paper-ink-soft: "#5E5880"
  paper-ink-muted: "#66617F"
  paper-seal: "#B92D37"
  paper-teal: "#1B6F63"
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
  ledger: "14px"
  seal: "9999px"
spacing:
  xs: "8px"
  sm: "12px"
  md: "16px"
  lg: "20px"
  xl: "24px"
  xxl: "32px"
components:
  button-primary:
    backgroundColor: "{colors.black}"
    textColor: "{colors.ink}"
    typography: "{typography.title-medium}"
    rounded: "{rounded.ledger}"
    height: "56px"
  button-primary-disabled:
    backgroundColor: "{colors.rule}"
    textColor: "{colors.ink-muted}"
  button-outlined:
    backgroundColor: "transparent"
    textColor: "{colors.ink}"
    typography: "{typography.title-medium}"
    rounded: "{rounded.ledger}"
    height: "56px"
  button-text:
    textColor: "{colors.ink}"
    typography: "{typography.label-large}"
  fab:
    backgroundColor: "{colors.black}"
    textColor: "{colors.ink}"
    rounded: "{rounded.ledger}"
  input-ledger:
    backgroundColor: "{colors.page}"
    textColor: "{colors.ink}"
    typography: "{typography.body-large}"
    rounded: "{rounded.ledger}"
    padding: "18px 16px"
  app-bar:
    backgroundColor: "{colors.band}"
    textColor: "{colors.ink}"
    typography: "{typography.headline-small}"
    height: "72px"
  list-row:
    textColor: "{colors.ink}"
    typography: "{typography.body-large}"
    padding: "12px 16px"
  navigation-bar:
    backgroundColor: "{colors.band}"
    textColor: "{colors.ink-soft}"
    typography: "{typography.label-medium}"
  snackbar:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.ground}"
    typography: "{typography.body-medium}"
  ledger-seal:
    backgroundColor: "transparent"
    textColor: "{colors.seal}"
    rounded: "{rounded.seal}"
    size: "36px"
---

# Design System: viOS

## Overview

**Creative North Star: "Indigo Ledger"**

viOS is a household ledger, modelled on the Japanese kakeibo. Screens that hold data are now night screens under a coloured glow (see Night screens and the glow, which supersedes the paper-and-band description for those screens). The original description follows. It has two kinds of screen. **Shell screens** (settings) stand on the full deep indigo ground: `AppTheme.dark()`. **Ledger screens** that hold data (finance, and later gym and runs) are the kakeibo page: pale indigo-washed paper under an indigo band with rounded lower corners, with white sheets for anything you write on: `AppTheme.paper()`, applied per route in the router. Neither follows the system light/dark setting. **Login** is the paper world's blank sheet: plain white in the paper theme, with no band (see Login below). Structure comes from the ledger itself rather than from cards: a header band, a sheet or page for anything you write on, hairline rules between rows, and a red seal stamped on whatever has gone past its limit.

The page is quiet and typographic. A Playfair Display serif carries the wordmark, screen titles and section heads; Geist carries reading text, controls and every number, with tabular digits so amounts align in columns. Colour is spent sparingly: ink and lavender greys do almost all the work, black marks the single primary action on indigo screens with gold as a quiet accent, teal means income or a positive state, and seal red means over-limit or error.

Density is phone-first and thumb-led: generous 24px side margins, the primary action and inputs pushed into the lower third, and the headline region left open above. The world explicitly refuses the grey Material card stack with an indigo accent; depth is tonal, never shadowed.

**Key Characteristics:**
- Two surfaces: full indigo (#231942) for shell screens, kakeibo paper under an indigo band for ledger screens, and a plain white sheet for login. Indigo always marks the brand: the ground, the band, or login's tile and button.
- Ledger structure: band, page, rule, seal instead of cards and shadows.
- Serif for titles and the wordmark, sans for reading and all figures; tabular digits.
- One primary action per screen in the action colour: black on indigo, indigo on paper. Gold is an accent.
- One corner radius (14px) for every rounded surface; fields open at the top and close on a single underline.
- Short, strong ease-out motion that drops movement (keeps fades) under reduced motion.

## Colors

A cool, blue-violet indigo family with one warm accent and two semantic signals.

### Primary
- **Ledger Ink** (`ink`): the Material `primary` and every default foreground: body text, titles, focused field rules, text and outlined buttons, progress indicators, selected tabs and date cells. Ink, not gold, is primary so that any un-themed component falls back to ink. 14.6:1 on ground.

### Secondary
- **Night Black** (`black`): the single primary action on an indigo screen (the filled button or the FAB), with an ink label (20:1).
- **Lamplight Gold** (`gold`): the accent. The text cursor, selection handles and 30% selection wash, plus small highlights and marks of attention. Never a button fill.

### Tertiary
- **Credit Teal** (`teal`): income, positive change, and the "on" state of switches, checkboxes, radios, sliders, and today's date.
- **Seal Red** (`seal`): over-limit and errors only: error text, error field rules, the inline sign-in error, and the Ledger Seal. 5.2:1 on ground, 4.6:1 on page.

### Neutral
- **Night Indigo** (`ground`): the scaffold and Material `surface`; the brand colour and the ground of every shell screen.
- **Header Band** (`band`): the deeper strip behind app bars, the navigation bar and date-picker headers.
- **Ledger Page** (`page`): the lifted fill of inputs, the navigation indicator, the date-picker body, inactive tracks; anything written on.
- **Hairline Rule** (`rule`): dividers between ledger rows, disabled field rules and disabled button fill.
- **Field Outline** (`outline`): resting rules on interactive fields, outlined-button and checkbox borders, switch track outline. 3.3:1 on page.
- **Soft Ink** (`ink-soft`): secondary text (`onSurfaceVariant`), subtitles, small body text, labels, idle icons and field labels. 8.1:1 on ground, 7.2:1 on page.
- **Muted Ink** (`ink-muted`): hint text and disabled button text only. 5.0:1 on page.

### Paper (ledger screens)
The kakeibo page. Ink is the brand indigo; signals are darkened to stay readable on paper.
- **Paper** (`paper-ground` #E9ECF4): the scaffold of ledger screens.
- **Sheet** (`paper-sheet` #FFFFFF): lists, inputs, anything written on. Replaces `page`.
- **Band**: the brand indigo (#231942) with ink text and icons, rounded 28px at the bottom corners.
- **Paper Ink** (`paper-ink` #231942): text, primary, and the one primary action (indigo filled button or FAB, light label). 13.8:1 on paper.
- **Soft / Muted Ink** (`paper-ink-soft` #5E5880, 5.6:1 on paper; `paper-ink-muted` #66617F, 5.2:1 on sheet).
- **Seal / Teal** (`paper-seal` #B92D37, `paper-teal` #1B6F63): the same meanings, darker for paper.
- **Rule / Outline** (`paper-rule` #DDE1EC, `paper-outline` #8C86A8, 3.5:1 on sheet).

### Named Rules
**The One Action Rule.** One primary action per screen (a filled button or a FAB) in the action colour: black on indigo screens, indigo on paper screens. Every other control draws in ink, teal or the page colour.

**The Gold Accent Rule.** Gold is an accent on indigo screens: cursor, selection, small highlights. It never fills a button, and never appears on paper, where it falls to 1.4:1.

**The Surfaces Rule.** Shell screens (settings, anything without data) are full indigo. Screens that hold data are night screens: near-black indigo under the glow (see Night screens). Login is the one plain white sheet. Never add another surface, a neutral grey ground, or follow the system light/dark setting.

**The Signal Rule.** Teal means positive, seal red means over-limit or error. Neither is used decoratively.

## Typography

**Display Font:** Playfair Display (Google Fonts static instances, weights 700 and 800)
**Body Font:** Geist (Google Fonts static instances, weights 400, 500, 600, 700; tabular digits switched on in the theme)

**Character:** A high-contrast Playfair serif gives headings a fancier, editorial voice; Geist is a tight, modern sans that keeps entry and numbers crisp. Geist sets its own tight tracking in every role (Material's loose defaults read as stock Android); the owner chose this pair on 24 Oct 2026 over Zen Kaku Gothic and Shippori Mincho. Sizes stay on the Material 3 scale (logical px, scaled by the system font-size setting), so only family, weight, tracking and colour are customised.

### Hierarchy
- **Display, total** (sans 700, 57px, 1.05, -1.5px): large money totals.
- **Display, entry** (sans 700, 76px, 1.05, -2px; tighter crowds the decimal point): the amount being typed on New entry, where it's the only thing on the screen (Family-style). Shrinks to fit rather than clip.
- **Display, wordmark** (serif 800, 88px, 0.95, -4px): the "viOS" wordmark, set large like a cover title. It scales down to fit rather than clip at large system text.
- **Display, small** (sans 700, 36px, -1px): secondary totals.
- **Headline** (serif 800, 32/28/24px, tracking -0.5/-0.3/0px): screen titles and the month; `headline-small` is the app-bar title.
- **Title, large** (serif 600, 22px): section heads and empty-state lines.
- **Title, medium** (sans 700, 16px): button labels and list-row amounts (leading and trailing text).
- **Title, small** (sans 500, 14px): tab labels.
- **Body** (sans 400, 16/14/12px): field input and labels, row titles, messages; `body-small` is soft ink and serves row subtitles and validation messages.
- **Label** (sans 500, 14/12/11px): text buttons in ink; navigation labels and small labels in soft ink.

### Named Rules
**The Serif Heads, Sans Figures Rule.** Serif is for the wordmark, screen titles and section heads. Every number, control and reading line is sans, so figures stay tabular and align.

**The System Scale Rule.** Never hard-code font sizes on screens; pick a theme role so text follows the owner's font-size setting. The one exception is the Ledger Seal's stamped word, which is sized to its ring.

## Layout

Single-column phone layout. Screens take 24px horizontal margins (`xl`) inside the safe area. Vertical rhythm steps through 8, 12, 16, 20, 24 and 32px: 12px between stacked fields and between a title and its subtitle, 20px before a head rule or before the primary button, 32px of breathing room below the last action. Fields pad 16px horizontally and 18px vertically; list rows pad 16px horizontally with 12px minimum vertical padding.

Content is thumb-led: on entry screens the title block sits in the upper third and inputs plus the primary action are pushed to the bottom with flexible space (1:3) between, inside a scroll view so the keyboard and large system text never trap the form. Primary and outlined buttons are full width at 56px tall. App bars are 72px tall.

## Elevation & Depth

Flat, tonal depth only. There are no shadows: app bars and navigation run at elevation 0 with surface tint disabled. On indigo screens depth is a three-step tonal stack: band (deepest, headers) below ground (the screen) below page (the written-on surface). On paper screens the indigo band sits over the paper, and white sheets lift off it. Separate with hairline rules where needed. Floating snackbars invert to ink on ground rather than lifting.

### Named Rules
**The No-Card Rule.** Do not stack grey elevated cards. Group content as ledger rows on the page tone, divided by rules.

## Shapes

One radius, 14px, on every rounded surface: filled and outlined buttons, the FAB, and the top corners of input fields. The one exception is the paper band, whose lower corners round at 28px like a notebook cover. Fields are ledger lines: page fill, rounded top corners, square bottom closed by a single underline (1px at rest, 2px when focused). Dividers are 1px hairlines with no inset styling. The only circle is the Ledger Seal, a 2px ring rotated -8 degrees like a hand-pressed hanko.

## Components

### Buttons
Calm and decisive: one black slab, everything else in ink.
- **Shape:** gently rounded (14px), full width, 56px tall.
- **Primary (filled):** black with an ink `title-medium` label (paper: indigo with a light label). Disabled: rule fill with muted ink label. Scales to 0.97 while pressed (140ms, strong ease-out); a loading state cross-fades the label to a 22px spinner in the label colour with a slight blur (180ms).
- **Outlined:** transparent with ink label and a 1px field-outline border, same size and radius.
- **Text:** ink `label-large`, no fill.
- **Icon buttons:** soft ink.
- **FAB:** black on indigo (indigo on paper), 14px radius; it counts as the screen's one primary action.

### Inputs / Fields
- **Style:** page fill, 14px top corners, 1px outline underline, 16px by 18px padding. Label in soft ink `body-large`, floating label in ink `body-medium`, hint in muted ink, suffix icons in soft ink.
- **Focus:** the underline turns ink and thickens to 2px. Cursor and selection are gold (the accent).
- **Error:** underline turns seal red (2px when focused); the message sits below in seal red `body-small` and may wrap to 3 lines so large system text never truncates it. Form-level errors appear inline above the primary action as a seal-red outlined error icon plus `body-medium` text, growing their slot and fading in from 0.97 scale.
- **Disabled:** underline drops to the rule colour.

### Lists
- **Rows:** ink `body-large` title, soft ink `body-small` subtitle, `title-medium` leading and trailing text for amounts, soft ink icons; 16px side padding, 12px minimum vertical padding; rows divided by 1px rules.

### Navigation
- **App bar:** header band, flat, 72px tall, serif `headline-small` title in ink. On paper screens the band is brand indigo with 28px rounded lower corners, and its title and icons stay light.
- **Navigation bar:** header band with a page-coloured selection indicator; selected icons ink, idle icons soft ink, `label-medium` labels.
- **Tabs:** ink selected label and indicator, soft ink idle labels in `title-small`, rule divider.

### Selection controls
Selected state is teal: switch track (with ground thumb), checkbox fill (with ground check), radio dot, slider. Idle controls use the outline colour; the switch's idle thumb is soft ink on a page track.

### Ledger Seal (signature)
The ledger's red stamp for anything past its limit: a 36px seal-red ring (2px) rotated -8 degrees, holding a short bold word (default "over") at 30% of the ring size. It announces itself to screen readers by label ("Over limit"), not by its stamped text. Built and ready; not yet placed on a shipped screen.

### Night screens and the glow (finance home, shipped Oct 2026)
Replaces the paper-and-band plan for screens that hold data; the owner picked it on 24 Oct 2026 from the mockups (inspired by Partiful's home and Klarna's payments screen). `AppTheme.night()`, applied per route in `app_router.dart`.
- **Ground:** near-black indigo (`night-ground`). Cards and tiles sit on `night-card` with the 14px radius; tracks and the lifted "All transactions" card use `night-rule`.
- **The glow:** violet, blue, pink and deep-violet light across the very top (behind the status bar), melting into the ground by about 300px, with no visible edge. Drawn as radial gradients in `GlowBackdrop` (`lib/core/widgets/glow_backdrop.dart`); it stays fixed while content scrolls over it, and content is clipped below the status bar. It's the one colourful moment on the screen. Static for now; motion may come later.
- **Order, top to bottom (Klarna layout):** the month in a pill (dark wash, so ink keeps its contrast on the glow), a plain label ("Left to spend", or "Over budget"), the big total in `display-total` (seal red when negative, shrinks to fit rather than truncate), then one plain-language line in `night-note` ("7 days to go. Eat Out is $18.40 over, the rest is on track."). Then a sideways row of cards, then "Recent".
- **Cards:** 148px wide, a 40px colour tile with a white icon, the name in `title-medium`, one or two `body-small` lines, and a 3px bar for categories. The first card is always "All transactions". Over-limit shows as seal-red text and a full seal-red bar, not a stamp; the owner didn't want an "over" tag.
- **Category colours:** expense categories take the glow colours in order (violet, pink, blue, deep, then outline lavender) and keep that colour everywhere; income uses the dark teal tile; bills, savings and debt use the lavender. These are identity colours, so the Signal Rule's teal and seal still mean only positive and over.
- **Primary action:** a light FAB (ink with a ground-coloured +) bottom right, with the 0.97 press scale. On night screens the action colour is ink, because black vanishes on the ground.
- **Tool pills** (picked 25 Oct 2026, "Home A6"): under the summary line, a slim wrapping row of `night-card` pills (stadium shape, 48px tall, 18px ink icon, `label-large` 600): **Budget** and **Analytics**. A module's occasional tools live here rather than in tabs.
- **Hold the + for more:** a tap logs an entry; holding (with a medium haptic) dims Home with a `night-ground` 60% scrim and stacks **Split a bill** and **New entry** above the button as `night-card` rows (14px radius, 48px tall), while the + turns into a close ×. Tap outside or back closes it. Screen readers get it as the button's long-press action ("More ways to log"). The menu only exists while open.

### Budget setup and the donut (shipped Oct 2026)
The owner picked "Budget C" from the mockups on 25 Oct 2026. A night screen reached from Home's Budget pill (or "Set up budget" when there's no budget yet).
- **Overview:** back, then the month in a pill with previous and next arrows (the plan saves from that month on). It opens on the current month and only goes back, never into future months, and never before November 2026 (the first budget month; until then it shows November). A 280px donut of income by group, with "Left to assign" (or seal-red "Over-planned"), the amount, and "of $income" in the hole. Below it, one ledger row per group (Income first): a 12px colour key, the name, "39% of income", the total, and a chevron. Footer: a `body-small` note on what saving does, then the one ink action, "Save budget" or "Save 3 changes" (disabled with nothing to save).
- **Group screen:** the group's name in `headline-large` with Reorder beside it, its share of income, a donut of its categories with the group total in the hole, category rows (due day as the subtitle for bills and debt), and "Add to Bills". The action becomes "Done" and the note counts the changes waiting. Tapping a row opens a sheet with name, monthly amount and due day, then Done full width with Remove as a soft text button under it (stacked, so neither label is squeezed at large text).
- **Donut:** 22/240 stroke, a 3px ground gap between slices, slivers drawn as a hairline. Tapping a slice opens that group; the rows below do the same for anyone who can't hit a sliver. The ring is one image to screen readers ("Income by group: Savings $200.00, ...").
- **Chart colours** (`ChartColors`): savings `#3987E5`, bills `#C98500`, expenses violet `#8A5CF6`, debt `#D55181`, unassigned `night-rule`, track `night-card`. Picked with the dataviz validator so neighbouring slices stay apart for colour-blind eyes on `night-ground`; the glow colours don't. A group's categories are lighter shades of its colour. These are chart identity colours: in the budget only, never for signals.
- **Leaving with unsaved edits** (back, or another month) asks "Discard 3 changes?" — the one confirmation in the app, because it's the one place work can be lost.

### Login
Built from the Paper "01 Login" artboard. The page is a white sheet (`PaperColors.sheet`) in the paper theme with dark status-bar icons. From the top: a 56px indigo tile (14px radius) holding a white forward arrow (decorative, hidden from screen readers); the 88px wordmark; a short soft-ink `body-large` tagline. In the thumb zone: two caps-labelled fields, then the indigo Sign in button with its label on the left and a forward arrow on the right. Caps labels are `label-medium` bold with 1.4px tracking, drawn above an unfilled field that keeps the theme's single underline; they are visual only, and the field carries the name for screen readers. The Sign in label is bold.

### Motion
Shared tokens only: strong ease-out (0.23, 1, 0.32, 1) for entering and press responses, strong ease-in-out (0.77, 0, 0.175, 1) for on-screen movement; durations 140ms press, 180ms fast, 250ms medium, 300ms enter, 50ms stagger. Screens enter with a staggered fade plus 8px rise; routes cross-fade. Under the OS reduced-motion setting, fades stay and all movement (rise, shake, press scale, error scale) is dropped.

## Do's and Don'ts

### Do:
- **Do** put shell screens (settings) on the full indigo ground, data screens on paper under an indigo band, and login on the white sheet, via `AppTheme.dark()` / `AppTheme.paper()`.
- **Do** give each screen one primary action in the action colour: black on indigo, indigo on paper. Use gold only as an accent.
- **Do** build fields as ledger lines: page fill, 14px top corners, one underline that turns ink and 2px on focus.
- **Do** set titles and section heads in Playfair Display and every figure in Geist with tabular digits.
- **Do** use theme text roles rather than fixed sizes so text follows the system font-size setting, and let validation messages wrap to 3 lines.
- **Do** mark over-limit rows with the Ledger Seal and its semantic label, not with colour alone.
- **Do** use the shared Motion curves and durations, and drop movement (keep fades) when reduced motion is on.

### Don't:
- **Don't** use the action colour for secondary buttons, chips or decoration; don't fill buttons with gold, and never put gold on paper.
- **Don't** add a third surface, a neutral grey ground, or follow the system light/dark setting.
- **Don't** use drop shadows or elevated cards; separate with the band/ground/page tones and hairline rules.
- **Don't** use teal or seal red for anything but positive and over-limit/error meaning.
- **Don't** introduce a second corner radius beside 14px on buttons, fields or containers (the seal's ring is the only drawn circle).
- **Don't** set numbers in the serif.
