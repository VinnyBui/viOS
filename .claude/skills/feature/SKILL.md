---
name: feature
description: Use when the owner wants a new viOS feature or screen, or a change to what data a screen shows. Runs the whole team flow — spec, mocks, owner pick, build plan, backend + Flutter build, QA, device check, App Map, docs — with the owner deciding at four points.
argument-hint: "<module> <feature idea>"
---

# Feature flow

The main session is PM and tech lead. It's the only one that talks to the owner: one question at a time, short and direct. Agents do the work and return short reports. Pass them file paths, not pasted text.

The owner decides at four points (★). Never skip past one.

## 1. ★ Describe
Ask what the owner wants to see and why, one question at a time, until the feature is clear. A question from the owner isn't a go-ahead.
Then run `/empirical-research` on the idea and bring the owner its recommendation. Skip it if it already ran.

## 2. Spec
→ `product-researcher` with the owner's words and the research findings, which go in the spec under `## Evidence`. It writes `docs/specs/<module>-<feature>.md`.
Bring its open questions to the owner one at a time, then write the answers into the spec.

## 3. ★ Mocks and pick
→ `designer` (mode `draft`, spec path). It gives the feature its own page on the mockups canvas (e.g. "First run (PR 34)") and puts 2–3 `· Draft` flows there.
Check the drafts against `design-principles`, choose the one to recommend and log it in `picks.md` before asking.
Tell the owner which canvas row to look at and ask the pick question with short labels, your recommendation and the principle behind it. The owner still picks; log the pick. Never show options in chat.
→ `designer` (mode `approve`, the pick and notes). It critiques, fixes, marks the pick `· Approved`, removes the other drafts and adds it to the App Map as "Approved, not built". The approved mocks stay on the feature page, in app-flow order, through build and QA, so the owner sees exactly what the PR ships before merging.
Add `/prototype` only if a gesture or motion needs feeling (throw it away after).

## 4. Build plan (main session)
Write `## Implementation plan` into the spec (use `superpowers:writing-plans` for structure): the exact files, the repository interface, each widget with its values from the approved artboard source mapped to theme tokens, the screens_test additions, the tests. It must be complete enough for a Sonnet engineer to follow without design judgment. Name every file to read and edit, and the existing widgets and tokens to reuse, so agents don't explore.

## 5. Build
→ `backend-engineer` (if the feature needs data) and → `flutter-engineer`, **in parallel**, both with the spec path. One screen or file group per run; if the plan is bigger, split it into sequential runs. The Flutter side works against the interface and the fake.
If the backend wrote a migration: ask the owner, then apply it (Supabase MCP `apply_migration`, or `supabase db push`).

## 6. Harden
→ `qa` with the spec path. Its punch list → `flutter-engineer` (Fix mode). Repeat until QA says clean. Optionally → `code-quality-reviewer`.

## 7. ★ Device check
Run `/device-check` with the owner. Fix what it finds through `flutter-engineer`.
Run `/security-review` on the branch.

## 8. App Map
→ `map-keeper`: re-render the new and changed screens, swap them onto the App Map, rename the artboard `· Shipped Mon YYYY`. Leave the feature page in place until the owner signs off after merge.

## Token budget
- Brief each agent once, with every instruction and all feedback in one message. A rerun rebuilds its whole context.
- Do work inline when it takes about a dozen tool calls or fewer (for example small fixes after QA). An agent costs about 25k tokens before it starts.
- Agents run only the tests for what they touched. The full `flutter analyze` and `flutter test` run once, in QA.
- After steps 4, 6 and 8, tell the owner this is a good point to `/compact` or start a fresh session. The spec holds the state.

## 9. ★ Approve and close
Report what every step found (and which couldn't run). Ask the owner to approve. Then commit on a branch off `main` and have `pr-writer` open a PR (no Claude attribution). Work through the Claude review until it says the PR is clean (see PR review in AGENTS.md), merge when the owner says go, and delete the branch.
→ `release-docs` (mode docs, spec path): updates the docs and deletes the spec. Add the feature's row to `project-goals`. Put those changes in their own PR, the same way.
Once merged and the owner signs off: move the finished boards onto the App Map page and delete the feature page.
