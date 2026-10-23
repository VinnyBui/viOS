---
name: viOS
description: A personal life tracker kept like a household ledger at night, on a deep indigo ground.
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
  seal: "#F0626E"
  teal: "#7FD6C9"
typography:
  display-total:
    fontFamily: "ZenKakuGothicNew"
    fontSize: "57px"
    fontWeight: 700
    lineHeight: 1.05
    letterSpacing: "-1.5px"
    fontFeature: "tabular digits baked into the bundled font"
  display-wordmark:
    fontFamily: "ShipporiMincho"
    fontSize: "45px"
    fontWeight: 800
    lineHeight: 1.05
    letterSpacing: "-1.5px"
  display-small:
    fontFamily: "ZenKakuGothicNew"
    fontSize: "36px"
    fontWeight: 700
    lineHeight: 1.22
    letterSpacing: "-1px"
  headline-large:
    fontFamily: "ShipporiMincho"
    fontSize: "32px"
    fontWeight: 800
    lineHeight: 1.25
    letterSpacing: "-0.5px"
  headline-medium:
    fontFamily: "ShipporiMincho"
    fontSize: "28px"
    fontWeight: 800
    lineHeight: 1.29
    letterSpacing: "-0.3px"
  headline-small:
    fontFamily: "ShipporiMincho"
    fontSize: "24px"
    fontWeight: 800
    lineHeight: 1.33
    letterSpacing: "0px"
  title-large:
    fontFamily: "ShipporiMincho"
    fontSize: "22px"
    fontWeight: 600
    lineHeight: 1.27
    letterSpacing: "0px"
  title-medium:
    fontFamily: "ZenKakuGothicNew"
    fontSize: "16px"
    fontWeight: 700
    lineHeight: 1.5
    letterSpacing: "0.15px"
  title-small:
    fontFamily: "ZenKakuGothicNew"
    fontSize: "14px"
    fontWeight: 500
    lineHeight: 1.43
    letterSpacing: "0.1px"
  body-large:
    fontFamily: "ZenKakuGothicNew"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: "0.5px"
  body-medium:
    fontFamily: "ZenKakuGothicNew"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: 1.43
    letterSpacing: "0.25px"
  body-small:
    fontFamily: "ZenKakuGothicNew"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: 1.33
    letterSpacing: "0.4px"
  label-large:
    fontFamily: "ZenKakuGothicNew"
    fontSize: "14px"
    fontWeight: 500
    lineHeight: 1.43
    letterSpacing: "0.1px"
  label-medium:
    fontFamily: "ZenKakuGothicNew"
    fontSize: "12px"
    fontWeight: 500
    lineHeight: 1.33
    letterSpacing: "0.5px"
  label-small:
    fontFamily: "ZenKakuGothicNew"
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
    backgroundColor: "{colors.gold}"
    textColor: "{colors.ground}"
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
    backgroundColor: "{colors.gold}"
    textColor: "{colors.ground}"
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

viOS is a household ledger kept at night. Every screen stands on the same deep indigo ground (the brand colour, so the app is dark-only by design: `themeMode` is fixed to dark and there is no light scheme). Structure comes from the ledger itself rather than from cards: a deeper header band, a slightly lifted ledger page for anything you write on, hairline rules between rows, and a red seal stamped on whatever has gone past its limit.

The page is quiet and typographic. A Shippori Mincho serif carries the wordmark, screen titles and section heads; Zen Kaku Gothic New carries reading text, controls and every number, with digits re-spaced to equal widths so amounts align in columns. Colour is spent sparingly: ink and lavender greys do almost all the work, gold appears once per screen on the single primary action, teal means income or a positive state, and seal red means over-limit or error.

Density is phone-first and thumb-led: generous 24px side margins, the primary action and inputs pushed into the lower third, and the headline region left open above. The world explicitly refuses the grey Material card stack with an indigo accent; depth is tonal, never shadowed.

**Key Characteristics:**
- Dark-only on the #231942 indigo ground; the ground is the brand.
- Ledger structure: band, page, rule, seal instead of cards and shadows.
- Serif for titles and the wordmark, sans for reading and all figures; tabular digits.
- Gold reserved for the one primary action per screen.
- One corner radius (14px) for every rounded surface; fields open at the top and close on a single underline.
- Short, strong ease-out motion that drops movement (keeps fades) under reduced motion.

## Colors

A cool, blue-violet indigo family with one warm accent and two semantic signals.

### Primary
- **Ledger Ink** (`ink`): the Material `primary` and every default foreground: body text, titles, focused field rules, text and outlined buttons, progress indicators, selected tabs and date cells. Ink, not gold, is primary so that any un-themed component falls back to ink. 14.6:1 on ground.

### Secondary
- **Lamplight Gold** (`gold`): the single primary action on a screen (the filled button or the FAB), plus the text cursor, selection handles and 35% selection wash. Ground-coloured text on gold reads at 10.1:1.

### Tertiary
- **Credit Teal** (`teal`): income, positive change, and the "on" state of switches, checkboxes, radios, sliders, and today's date.
- **Seal Red** (`seal`): over-limit and errors only: error text, error field rules, the inline sign-in error, and the Ledger Seal. 5.2:1 on ground, 4.6:1 on page.

### Neutral
- **Night Indigo** (`ground`): the scaffold and Material `surface`; the brand colour and the ground of every screen.
- **Header Band** (`band`): the deeper strip behind app bars, the navigation bar and date-picker headers.
- **Ledger Page** (`page`): the lifted fill of inputs, the navigation indicator, the date-picker body, inactive tracks; anything written on.
- **Hairline Rule** (`rule`): dividers between ledger rows, the login head rule, disabled field rules and disabled button fill.
- **Field Outline** (`outline`): resting rules on interactive fields, outlined-button and checkbox borders, switch track outline. 3.3:1 on page.
- **Soft Ink** (`ink-soft`): secondary text (`onSurfaceVariant`), subtitles, small body text, labels, idle icons and field labels. 8.1:1 on ground, 7.2:1 on page.
- **Muted Ink** (`ink-muted`): hint text and disabled button text only. 5.0:1 on page.

### Named Rules
**The One Gold Rule.** Gold marks the one primary action on a screen (a filled button or a FAB) and nothing else besides the text cursor and selection. Every other control draws in ink, teal or the page colour.

**The Indigo Ground Rule.** The app is dark-only. #231942 is the ground of every screen; never add a light scheme or a neutral grey surface.

**The Signal Rule.** Teal means positive, seal red means over-limit or error. Neither is used decoratively.

## Typography

**Display Font:** Shippori Mincho (bundled Latin subset, weights 600 and 800)
**Body Font:** Zen Kaku Gothic New (bundled Latin subset, weights 400, 500, 700; digits re-spaced to equal widths)

**Character:** A sharp, high-contrast Japanese Mincho serif gives titles the feel of a hand-kept book; the rounded, open Zen Kaku sans keeps entry and numbers calm and legible. Sizes stay on the Material 3 scale (logical px, scaled by the system font-size setting), so only family, weight, tracking and colour are customised.

### Hierarchy
- **Display, total** (sans 700, 57px, 1.05, -1.5px): large money totals.
- **Display, wordmark** (serif 800, 45px, 1.05, -1.5px): the "viOS" wordmark.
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

Flat, tonal depth only. There are no shadows: app bars and navigation run at elevation 0 with surface tint disabled. Depth is a three-step tonal stack: band (deepest, headers) below ground (the screen) below page (the written-on surface), separated where needed by a hairline rule. Floating snackbars invert to ink on ground rather than lifting.

### Named Rules
**The No-Card Rule.** Do not stack grey elevated cards. Group content as ledger rows on the page tone, divided by rules.

## Shapes

One radius, 14px, on every rounded surface: filled and outlined buttons, the FAB, and the top corners of input fields. Fields are ledger lines: page fill, rounded top corners, square bottom closed by a single underline (1px at rest, 2px when focused). Dividers are 1px hairlines with no inset styling. The only circle is the Ledger Seal, a 2px ring rotated -8 degrees like a hand-pressed hanko.

## Components

### Buttons
Calm and decisive: one gold slab, everything else in ink.
- **Shape:** gently rounded (14px), full width, 56px tall.
- **Primary (filled):** gold with ground-coloured `title-medium` label. Disabled: rule fill with muted ink label. Scales to 0.97 while pressed (140ms, strong ease-out); a loading state cross-fades the label to a 22px ground-coloured spinner with a slight blur (180ms).
- **Outlined:** transparent with ink label and a 1px field-outline border, same size and radius.
- **Text:** ink `label-large`, no fill.
- **Icon buttons:** soft ink.
- **FAB:** gold on ground, 14px radius; it counts as the screen's one gold action.

### Inputs / Fields
- **Style:** page fill, 14px top corners, 1px outline underline, 16px by 18px padding. Label in soft ink `body-large`, floating label in ink `body-medium`, hint in muted ink, suffix icons in soft ink.
- **Focus:** the underline turns ink and thickens to 2px. Cursor and selection are gold.
- **Error:** underline turns seal red (2px when focused); the message sits below in seal red `body-small` and may wrap to 3 lines so large system text never truncates it. Form-level errors appear inline above the primary action as a seal-red outlined error icon plus `body-medium` text, growing their slot and fading in from 0.97 scale.
- **Disabled:** underline drops to the rule colour.

### Lists
- **Rows:** ink `body-large` title, soft ink `body-small` subtitle, `title-medium` leading and trailing text for amounts, soft ink icons; 16px side padding, 12px minimum vertical padding; rows divided by 1px rules.

### Navigation
- **App bar:** header band, flat, 72px tall, serif `headline-small` title in ink, soft ink action icons.
- **Navigation bar:** header band with a page-coloured selection indicator; selected icons ink, idle icons soft ink, `label-medium` labels.
- **Tabs:** ink selected label and indicator, soft ink idle labels in `title-small`, rule divider.

### Selection controls
Selected state is teal: switch track (with ground thumb), checkbox fill (with ground check), radio dot, slider. Idle controls use the outline colour; the switch's idle thumb is soft ink on a page track.

### Ledger Seal (signature)
The ledger's red stamp for anything past its limit: a 36px seal-red ring (2px) rotated -8 degrees, holding a short bold word (default "over") at 30% of the ring size. It announces itself to screen readers by label ("Over limit"), not by its stamped text. Built and ready; not yet placed on a shipped screen.

### Motion
Shared tokens only: strong ease-out (0.23, 1, 0.32, 1) for entering and press responses, strong ease-in-out (0.77, 0, 0.175, 1) for on-screen movement; durations 140ms press, 180ms fast, 250ms medium, 300ms enter, 50ms stagger. Screens enter with a staggered fade plus 8px rise; routes cross-fade. Under the OS reduced-motion setting, fades stay and all movement (rise, shake, press scale, error scale) is dropped.

## Do's and Don'ts

### Do:
- **Do** put every screen on the indigo ground (#231942) and keep the app dark-only.
- **Do** give each screen at most one gold element: its primary filled button or FAB.
- **Do** build fields as ledger lines: page fill, 14px top corners, one underline that turns ink and 2px on focus.
- **Do** set titles and section heads in Shippori Mincho and every figure in Zen Kaku Gothic New so digits stay tabular.
- **Do** use theme text roles rather than fixed sizes so text follows the system font-size setting, and let validation messages wrap to 3 lines.
- **Do** mark over-limit rows with the Ledger Seal and its semantic label, not with colour alone.
- **Do** use the shared Motion curves and durations, and drop movement (keep fades) when reduced motion is on.

### Don't:
- **Don't** use gold for secondary buttons, chips, icons, highlights or decoration.
- **Don't** add a light theme or neutral grey surfaces.
- **Don't** use drop shadows or elevated cards; separate with the band/ground/page tones and hairline rules.
- **Don't** use teal or seal red for anything but positive and over-limit/error meaning.
- **Don't** introduce a second corner radius beside 14px on buttons, fields or containers (the seal's ring is the only drawn circle).
- **Don't** set numbers in the serif.
