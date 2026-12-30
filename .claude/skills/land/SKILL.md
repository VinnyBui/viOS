---
name: land
description: Use when a finished viOS change is ready for main. How every change reaches main - one commit on a land/ branch, checked and reviewed by GitHub, then landed and released. Replaces pull requests.
---

# Land a change

Nobody pushes to `main`. Push one commit to a `land/` branch and `.github/workflows/land.yml` checks that exact commit, has two separate Claudes review it (`reviewer` and `second-reviewer`, on different models, neither seeing the other's answer), and moves `main` to it. If anything fails or can't run, nothing lands.

## Before landing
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
git push origin HEAD:refs/heads/land/<what-it-does>
```
It takes about 5 to 10 minutes. Check back once after 10, not in a tight loop.
- **Landed:** the commit is on `main`. App changes start the release build; check it finishes too. The `land/` branch deletes itself.
- **Not landed:** read the failed job's annotations (`gh api repos/VinnyBui/viOS/check-runs/<job id>/annotations`). Once the whole run has finished, fix it, amend, and push again. Two review rounds at most; after that, stop and give the owner the finding.
- **Cancelled:** a newer landing took its place in the queue. Push again. Don't start one while another waits.
- **`main` moved:** rebase and push again. That doesn't count as a round.

## Limits
- Never push to `main`, weaken a check or a test, or word the message to get past a gate. GitHub doesn't stop you: the checks catch mistakes, and this rule keeps them meaningful.
- Never push a change under `.github/` to a `land/` branch, because it would run its own version of the checks. Open a pull request for the owner to merge.
- A migration goes on the live database only after the owner's yes, and before the code that needs it lands.
