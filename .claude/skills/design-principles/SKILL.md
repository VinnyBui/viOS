---
name: design-principles
description: Use when choosing between options for viOS — a layout, a behaviour, a default, what to leave out, what to fix first — or when recommending one to the owner. The owner's decision rules, each with the choice it came from.
---

# Design principles

How the owner decides. `DESIGN.md` covers how things look and `PRODUCT.md` what the app is for; this covers which option to choose.

**Status: draft.** The owner hasn't confirmed these yet. **Picked** means the owner made that choice. **Inferred** means the choices are real but the general rule is a guess.

## The principles

1. **Never lose an entry or log it twice.** Comes before any new feature. *Inferred:* the owner chose the vanishing bill, double logging and stuck workout uploads as the first three audit bugs to fix (PR 53).
2. **The problem is the headline.** One thing is big: whatever needs attention. The rest is one quiet line. *Picked:* Home leads with the worst category, not the total (PR 40), and lost its extra pill and divider when it felt crowded (PR 43).
3. **Cut what you wouldn't act on.** *Picked:* removed "Saved this month" and the "Other" row from Analytics (PR 37); Save shows on Budget only when something changed (PR 28).
4. **Money already spent logs itself. Money not yet spent waits for a tap.** *Inferred* from two picks: wallet payments add themselves (PR 20); a repeating bill shows 7 days early and waits (PR 36).
5. **Rank by the question the list answers.** *Inferred* from two picks: Top places ranks by visits, not dollars, and hides places visited once (PR 42); the worst category is the one most dollars over (PR 40).
6. **Extra steps live in a sheet.** The screen keeps one button or summary card, and the rest opens from it. *Picked:* "Add a bill" sheet (PR 31), repeating bills card and sheet (PR 36), Ask box that folds away (PR 39).
7. **Don't be clever with the owner's words.** Reuse the spelling they typed; don't guess that two different names match. *Picked:* no "7" = "Seven" matching (PR 38).
8. **Exact numbers come from the database, never from AI.** AI may find and explain. *Picked* for Ask (PR 39).
9. **Try costly or experimental things on the owner first.** Family gets the simple version. *Picked:* family sees charts, only the owner has Ask (PR 39).
10. **Keep only what's needed.** *Picked:* Ask chats are gone when the app closes (PR 39).
11. **Gestures do what the phone already taught you.** *Picked:* edge swipe goes back; a swipe inside the screen opens the sidebar (PR 33, replacing PR 30).
12. **No invented data.** *Picked:* the one exception is the first-run tour's labelled sample data (PR 34).

When two clash, the lower number wins. *Inferred.*

## Using them
- Recommend one option and name the principle behind it: "B, because of 2".
- If no principle covers the choice, say so. Don't stretch one to fit.
- The owner still picks at every ★ in `/feature`. A principle supports a recommendation; it never replaces the pick.

## Keeping score
Before showing the owner a choice, add a row to `picks.md` with your recommendation. Fill in the pick afterwards, and never change the recommendation. When the pick differs, ask why in one question and propose a change to the principle.

Once 10 rows of one kind exist and at least 9 match, ask the owner whether that kind of choice still needs them. Only the owner can drop a checkpoint. Merging, live database changes and anything that can't be undone always stay with the owner.
