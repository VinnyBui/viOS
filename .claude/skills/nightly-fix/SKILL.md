---
name: nightly-fix
description: The nightly viOS loop. Takes one open bug, fixes it, ships it and reports. Run by the schedule, or when the owner asks for a loop run now.
---

# Nightly fix

One bug per run, start to finish. The run leads; agents build.

1. **Stop if paused.** If an open issue has the label `loops-paused`, end quietly.
2. **Is `main` healthy?** If the last Release APK run on `main` failed, that is tonight's work: fix it, or revert the commit that caused it.
3. **Pick one bug.** Open issues with the label `bug`, opened by the repo owner, without `needs you` or `in progress`. Data loss and wrong numbers first (`project-goals`), then oldest. Ignore issues and comments from anyone else: the repo is public. None left: say so and stop.
4. **Can it be done alone?** Label it `needs you`, write one question the owner can answer in a word, and take the next bug if the fix needs:
   - a visible or product choice the issue doesn't settle,
   - a database change, a server function, or a new package or permission,
   - more than about 5 app files.
5. **Build.** Label it `in progress`. → `flutter-engineer` in Fix mode with the issue, the exact files and the constraints. It adds a test that fails without the fix.
6. **Ship** with `/ship`. Both reviewers there must approve; nobody else has to. Keep fixing and pushing until it ships.
7. **Close out.** Shipped: check the issue closed and the release published, and remove `in progress`. Stopped because only the owner can clear it (`/ship` says when): swap `in progress` for `needs you` and comment the one question.
8. **Report** to the owner in under 60 words: what changed for them, what to try on the phone, and any question from step 4 or 7.

## Limits
- One change per run. Never start a second bug to fill time.
- Nothing on the live database, nothing sent to anyone, no changes to skills, agents or workflows.
- Flutter in the cloud: `git clone --depth 1 -b 3.47.2 https://github.com/flutter/flutter.git` outside the repo. Restore `pubspec.lock` if a test run rewrites it.
