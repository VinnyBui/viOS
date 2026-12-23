---
name: ui-design
description: The viOS design playbook — Mobbin research, impeccable brief, draft flows on the mockups canvas, and the after-pick critique/approve pass. Use for UI workflow steps 2–5, normally run by the designer agent.
---

# viOS UI design (workflow steps 2–5)

## The canvas
- One canvas for the whole app: the **mockups canvas**, slug `d3f497c9-d89d-46c8-a833-42bffa5c7a67` (https://claude.ai/artifact/TB3WtE3p3zSQwAmKWx3EAi). Never publish a separate artifact for a mock.
- It's a Design canvas. Before the first change, read its type instructions: `read_file` path `SKILL.md`. Boards are `project/*.dc.html` files; positions and titles are in `project/canvas.json`.
- The **App Map** has its own page (MapFinance, MapSplit, MapFitness, side by side, grey `#F3F2EE`). Each feature's mocks go on that feature's own page (e.g. "First run (PR 34)").
- The owner edits the canvas too. Re-read `canvas.json` and any board right before you change it, and keep their edits.

## Mode `draft`
1. **Research.** Search Mobbin (`search_screens` / `search_flows`) for 3–6 screens from real apps that solve the same problem. Save the picks to the module's existing collection (`list_collections`); create one named after the module only if none exists.
2. **Brief.** Invoke `impeccable` to write a brief against `DESIGN.md`: the job of the screen, the data it shows, hierarchy, the one primary action, states (empty, error, loading).
3. **Mock 2–3 genuinely different versions** as one new row on the feature's page:
   - **Flows, not screens side by side.** Start, arrows labelled with what you tap, branches for alternatives, shared steps drawn once. The owner should understand the structure without reading.
   - **Layout:** one left-aligned column of rows. The row starts at x=0, its title note at the row's y, artboards 280px below it, 470px apart (390 wide + 80 gap). The next row starts 160px under the tallest board. New rows go at the bottom.
   - **Artboards:** 390×844, values from `DESIGN.md` only (night screens, the module's colour, Playfair titles, Geist for everything else including numbers, paper white primary action).
   - **Draft boards** have a pale yellow background `#FBF1CF`. Titles end in `· Draft`.
   - **Data:** realistic plus some worst-case-ish values (a long name, a large amount, an empty list). Neutral, generic names and places (Anna, Ben, Chris, Corner Bistro, cheeseburger). No culture-specific dishes, places or words.
   - **Copy:** facts only. No explainer copy about how something is calculated ("Split evenly", "tip split by …").
   - Make an artboard interactive only if a gesture or flow needs trying.
4. **Stop.** Report the row title and one line per option. Never show options as ASCII or text mock-ups; the owner looks at the canvas.

## Mode `approve` (after the owner picks)
1. Invoke `impeccable` to critique the picked version, then fix the mock. A mixed pick (one screen from A, another from C) becomes one combined flow.
2. Rename its artboards `· Approved`, switch the background to grey `#F3F2EE`.
3. **Remove the other drafts** and move the approved row into their place.
4. Add the approved screens to the module's App Map board, marked "Approved, not built" (the `app-map-update` skill has the map layout).

## Always
- `DESIGN.md` first. New colours or type go into `DESIGN.md` before any mock uses them, which only the owner can approve: ask through your report.
- Charts, totals and breakdowns: follow `dataviz`.
