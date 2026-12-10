---
name: app-map-update
description: Use to update the viOS App Map on the mockups canvas — re-render screens with dev/screens_test.dart, swap the PNGs and tap rings on the module's map board, and update artboard status labels. Normally run by the map-keeper agent.
---

# Update the App Map

## Where it is
- Mockups canvas slug `d3f497c9-d89d-46c8-a833-42bffa5c7a67` (https://claude.ai/artifact/TB3WtE3p3zSQwAmKWx3EAi). A Design canvas: read its type instructions first (`read_file` path `SKILL.md`).
- `project/canvas.json` holds each board's `x`, `y`, `w`, `h` and `title`. The map boards sit side by side at the top, y 280:
  - `project/MapFinance.dc.html`: "App Map · Finance and sign in · <Mon YYYY>"
  - `project/MapSplit.dc.html`: "App Map · Split · <Mon YYYY>"
  - `project/MapFitness.dc.html`: "App Map · Fitness · <Mon YYYY>"
- Each board is one absolutely positioned `<div>` (background `#F3F2EE`) holding screenshots, numbered rings on what you tap, and arrows with the same number to the screen that tap opens.

## Render
```bash
flutter test dev/screens_test.dart
```
Writes `build/screens/<name>.png` (390×844 at 2×) and `build/screens/rects.json`: per screen, ring number → `[left, top, width, height]` of the tappable widget in 390×844 coordinates. Rings use that rect (the widget, not its label); tab-bar rings shrink to the icon. A screen or tap missing from the test means it's missing from the map: report it, don't draw it.

## Update a board
1. `list_files`, then read the board file and `canvas.json` fresh, right before editing.
2. Upload each changed PNG as a canvas asset and point that screen's `<img>` at it. Update its rings from `rects.json` if they moved.
3. **Layout** for new screens: columns 690px apart, rows 1124px apart, the first row at y 440. Arrows into the next column pass through the gap; longer ones run along a corridor above the target's row. Grow the board's `w`/`h` in `canvas.json` if needed.
4. Approved-but-not-built screens carry the label "Approved, not built". When they ship, swap in real renders and drop the label.
5. Update the board title's month to the current `Mon YYYY` when its content changes.
6. Publish with `publish_files` (mode `patch`, `base_version` from `list_files`), or `edit_version` for a small text change. On a conflict, re-read and retry. Keep the owner's edits.

## Rules
- Real renders only, never hand-drawn screens ("don't guess… even the colour").
- A theme change means re-rendering every screen on every board.
- Sheets, dialogs and pickers don't need to be on the map for now.
- Shipped mock rows below the map: rename their artboards `· Shipped Mon YYYY`.
