---
name: empirical-research
description: Use when the owner brings a new viOS idea or ask, or wants to know what to build next, before any spec or mock. Checks it against the design principles and project goals, tests the riskiest assumption, and returns a recommendation.
argument-hint: "<idea or question>"
---

# Empirical research

Find out whether an idea is worth building before building it. Run by the main session; aim for about a dozen tool calls.

1. **Restate it** in one sentence: who does what, and what gets better.
2. **Goal.** Read `project-goals`. Name the goal it moves and measure where that goal stands now.
3. **Principles.** Read `design-principles`. List only the ones that support it or clash with it.
4. **What exists.** Check the code and open issues. Part of it may already be there, or shipped and unused.
5. **Test the riskiest assumption.** Name the one thing that would make the idea fail, then try it the cheapest way that could prove it wrong:
   - "This happens often enough to matter" → a read-only count on live data.
   - "The phone or API can do this" → a throwaway script or test, or the official docs if it can't be run here.
   - "This will feel right" → one interactive mock on the feature's canvas page.
   - "Other apps solve it this way" → 2–3 real apps on Mobbin.
6. **Report** in under 10 lines: build it, change it, or drop it, and why. Separate what you checked from what you're guessing. If the test couldn't run, say so; don't replace it with an opinion.

The owner decides. If it's a yes, continue with `/feature` or `/tweak` and put the findings in the spec under `## Evidence`.

## Limits
- Live data is read-only and counts only. The repo is public, so no personal numbers go in specs, commits or PRs.
- Throwaway code stays out of the repo.
- Skip this for bug fixes and small tweaks.
