---
name: ship
description: Use when a finished viOS change is ready for main. How every change reaches main - one commit on a ship/ branch, checked and reviewed by GitHub, then shipped. Replaces pull requests.
---

# Ship a change

Nobody pushes to `main`. Push one commit to a `ship/` branch and `.github/workflows/ship.yml` checks that exact commit, has two separate Claudes review it (`reviewer` and `second-reviewer`, on different models, neither seeing the other's answer), and moves `main` to it. If anything fails or can't run, nothing ships.

## Before shipping
- Features and visible changes: the owner has approved them (`/feature`, `/tweak`). Bug fixes with one clear right answer need no approval.
- QA or the builder has run analyze and the touched tests.

## The commit
One commit, on top of the latest `origin/main`, authored and committed as the owner (`Vinh <73513296+VinnyBui@users.noreply.github.com>`). No Claude credit.

```
Count last month's days in "This week"

Why the change was needed, in a sentence or two.

## What's new

- "This week" now counts every day since Monday, even when the month changed.

Fixes #47
```

- **`## What's new`** is required when app code changes. Everyday words: Obtainium shows it with the update.
- **`Fixes #N`**, on its own line, closes the issue. No other wording. For app code it also makes the workflow run the changed tests against the old code; they must fail there.
- **`Owner-approved: <what and when>`** is required for `supabase/`, `android/`, `scripts/`, packages, lint and test setup, agents, skills, `AGENTS.md`, `PRODUCT.md` and `DESIGN.md`. Write it only when the owner said yes to this change in their own words. It is a record, not a formality.
- The repo is public: no personal names, places, emails or amounts.

## Push and check
```bash
git push origin HEAD:refs/heads/ship/<what-it-does>
```
It takes about 5 to 10 minutes. Check back once after 10, not in a tight loop.
- **Shipped:** the commit is on `main`. App changes start the release build; check it finishes too. The `ship/` branch deletes itself. So does any other branch whose work is all on `main`, so push review fixes to your working branch too if it's on GitHub; otherwise it's kept.
- **Not shipped:** read the failed job's annotations (`gh api repos/VinnyBui/viOS/check-runs/<job id>/annotations`). Once the whole run has finished, fix it, amend, and push again. Keep going until it ships; there is no limit on rounds.
  - Every round answers every blocker with a real fix, and checks the rest of the change for the same mistake. Never push the same commit again hoping for a different answer.
  - The same blocker comes back: the approach is wrong, not the patch. Rethink it.
  - A blocker is mistaken: prove it with a test, or with a comment if the code misled the reviewer.
- **A job couldn't run** (network, a usage limit, or a reviewer that gave no answer): there is nothing to fix, so push the same commit again later, waiting longer each time.
- **Only the owner can clear it:** stop and ask one question, then carry on with the answer. That means a look or product choice, a live database change, a missing approval, the `loops-paused` label, or an account or key that stopped working. A hard bug or many rounds isn't a reason to stop.
- **Cancelled:** a newer change took its place in the queue. Push again under a new branch name; the old one still holds the commit, so pushing there does nothing. Don't start one while another waits.
- **`main` moved:** rebase and push again.

## Limits
- Never push to `main`, weaken a check or a test, or word the message to get past a gate. GitHub doesn't stop you: the checks catch mistakes, and this rule keeps them meaningful.
- Never push a change under `.github/` to a `ship/` branch, because it would run its own version of the checks. Open a pull request for the owner to merge.
- A migration goes on the live database only after the owner's yes, and before the code that needs it ships.
