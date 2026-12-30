---
name: weekly-audit
description: The weekly viOS loop that looks for new bugs and files them, so the nightly fix has a list. Run by the schedule, or when the owner asks for an audit.
---

# Weekly audit

Finds problems; never fixes them.

1. **Stop if** an open issue is labelled `loops-paused`, or 8 or more bugs are already waiting: the list is long enough.
2. **Where to look.** What landed since the last audit, plus one module in turn: Finance, Split, Fitness, then Settings with sign-in and onboarding. The last audit's report says which was last.
3. **Look for,** in `project-goals` order: lost or doubled entries, wrong totals, saves that stick or stop halfway, month and timezone edges, errors with no way forward, slow screens.
4. **Prove it.** File a bug only with steps that reach it, traced through the code or shown by a throwaway test. A hunch isn't an issue. Check open and closed issues for the same bug first.
5. **File** at most 5, worst first, label `bug`, with the headings Problem, Steps, Expected, Where. Add `needs you` when the fix needs a choice, a database change or a server function, and end with the question.
6. **Tidy the list.** Close issues that `main` already fixes, naming the commit. Remove `in progress` where nothing is running.
7. **Report** in under 80 words: what was checked, what was filed, what waits on the owner, and how the week's landings went (landed, blocked by the reviewer, reverted).

The repo is public: no personal data, and describe a security problem without how to exploit it; send those details to the owner instead.
