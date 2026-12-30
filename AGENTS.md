# AGENTS.md

viOS is one Android app that is the hub for its owner's day-to-day life. A few family members use it too, each with their own account and private data, so build for more than one user.

`PRODUCT.md` says what the app is for. Read `DESIGN.md` before touching any UI.

## Working with the owner

- Short, direct answers. Ask one question at a time.
- A question isn't a go-ahead: answer it and wait.
- Before designing tables or screens for a module, ask what the owner wants to see. Don't guess.
- The owner decides looks, features, live database changes, and edits to skills and agents. Bug fixes with one clear right answer go ahead without asking.
- Nothing is pushed to `main` directly. Every change goes through `/land`.

## What the code doesn't show

- App changes that land on `main` build and publish a release on their own. Everyone gets it through Obtainium, with the commit's `## What's new` section as the note. To sign release builds on a new PC, run `scripts/setup-release-signing.ps1` once.
- Sign-ups are off. The owner creates each account in the Supabase dashboard, so there is no sign-up screen to build.
- Per-user settings live in Supabase Auth `user_metadata`. Users can edit it themselves, so never use it in RLS or for any permission.
- `docs/specs/` holds only features in progress. A spec is deleted once its feature ships.
- `impeccable`, `emil-design-eng`, `break-ui`, `prototype`, `animate`, `review-animations` and `apple-design` (gestures, sheets) aren't in this repo. If a session doesn't have one, say which check was skipped.

## Team

The main session is PM and tech lead, and the only one that talks to the owner. Subagents do the work and return short reports. They never ask the owner, commit or push, and put open questions under "Needs owner".

- **New idea:** `/empirical-research`. **New screen, or a change to what a screen shows:** `/feature`. **Small visible change:** `/tweak`. The owner decides at every ★.
- **Landing:** `/land`. A change is done when its commit is on `main` and, for app changes, the release is published. Changes under `.github/` go through a pull request the owner merges. An open issue labelled `loops-paused` stops all landings and loops.
- **Token use:** do work of about a dozen tool calls or fewer in the main session, not an agent. Give each agent one scoped brief with exact file paths. The full `flutter analyze` and `flutter test` run once, in QA.

## Commands

```bash
# Emulator (Flutter doesn't list it; call it directly). Add -no-snapshot-load if boot hangs.
"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd viOS

flutter run --dart-define-from-file=env/dev.json   # or F5 "viOS (dev)" in VS Code
flutter analyze                                     # no errors or warnings; infos are fine
flutter test                                        # must pass
flutter test dev/screens_test.dart                  # App Map renders → build/screens/
flutter run -t dev/break_ui_login.dart              # worst-case harnesses (also break_ui_finance.dart)
```

## Rules

### Security and users
- Only the Supabase **publishable** key goes in the app. Never the secret or `service_role` key.
- `env/*.json` is gitignored. Never commit it or print its contents.
- Every table has row-level security scoped to `auth.uid()`, and every row has a `user_id`. Nothing (queries, RPCs, seeds, code) may assume there is only one user.
- No hard-coded owner data: names, currency, defaults and preferences are stored per user.
- Anything shared between users (e.g. a Split group) is designed with the owner first, with explicit RLS for who can see what.
- Future vault: ask before designing it. Secrets are never stored readable in plain text.

### Database
- The live schema always matches `supabase/migrations/`. Make each change as a new migration (`supabase migration new <name>`), not in the dashboard.

### UI
- `DESIGN.md` decides how screens look. New colours or type go there first, then into the theme.
- A UI change is done when:
  - screens use theme colours, `TextTheme` roles and `Motion` tokens, with no raw hex, ad-hoc font sizes or one-off durations;
  - nothing overflows and no number is cut off at 320dp wide and 200% text;
  - with reduced motion on, fades stay and movement is gone;
  - errors say what happened and what to do, with no raw server text;
  - every new screen or tap is in `dev/screens_test.dart`, and the App Map matches the app.
- Until a screen ships, the approved mock is the source of truth. After that, the app is.
- Report what each check found, and which checks couldn't run.

### Code style
- Match the surrounding code. Comment only where the why isn't obvious.
- Done when `dart format` changes nothing.
