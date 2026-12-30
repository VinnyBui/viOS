# AGENTS.md

viOS is a personal "operating system" in the loose sense: one Android app that is the hub for day-to-day life. Today that means **Finance** (with **Split** for bill math), **Fitness** and **Settings**. Email, contacts and a vault for passwords and important info come later.

The owner built it for themself first. A few family members (siblings) will also use it, each with their own account and private data. Build for more than one user.

Read `README.md` for setup, `PRODUCT.md` for product context and `DESIGN.md` before touching any UI.

## Working with the owner

- Short, direct answers. Ask one question at a time.
- A question isn't a go-ahead: answer it and wait.
- Before designing tables or screens for a module, ask what the owner wants to see. Don't guess.
- The owner decides looks, features, live database changes, and edits to skills and agents. Bug fixes with one clear right answer go ahead without asking.
- Nothing is pushed to `main` directly. Every change goes through `/land`.

## Stack

- Flutter + Supabase (Postgres + Auth), Riverpod 3, go_router.
- Android only, shipped as a sideloaded release APK. CI builds and signs it each time app code lands on `main` and publishes a GitHub Release for Obtainium (`.github/workflows/release-apk.yml`), with notes built from each commit's `## What's new` section (`scripts/release-notes.sh`). The APK is arm64 only. Local release builds use `android/key.properties` when present; one-time setup: `scripts/setup-release-signing.ps1`.
- Email/password auth. Sign-ups are disabled: the owner creates each account in the Supabase dashboard. Don't build a sign-up screen.
- Per-user app settings (nickname, which module opens first) live in Supabase Auth `user_metadata`, not a table. Never use them in RLS or for any permission.

## Layout

```
lib/
  main.dart                Supabase init, ProviderScope
  app.dart                 MaterialApp.router (themes per route)
  core/
    env.dart               compile-time config from env/dev.json
    router/app_router.dart routes + authRedirect (pure, unit-tested)
    supabase/              supabaseClientProvider
    theme/app_theme.dart   AppColors, AppFonts, the whole theme
    theme/motion.dart      shared curves and durations
    widgets/               shared widgets (cobalt, compact nav, date pill, module sidebar, module title, press, section label, settings sheet, skeleton)
  features/<module>/       auth, finance, split, fitness, onboarding, settings
    domain/                repository interfaces, models
    data/                  Supabase implementations + providers
    presentation/          screens and widgets
dev/                       dev-only entry points and harnesses (never shipped)
supabase/migrations/       schema as SQL
test/                      tests; fake repositories in test/fake_*.dart
docs/specs/                one spec per feature in progress; deleted once it ships
.claude/agents/            the team (below)
.claude/skills/            design-principles, project-goals, empirical-research;
                           team playbooks: feature, tweak, ui-design,
                           app-map-update, device-check, new-table, land;
                           loops: nightly-fix, weekly-audit, skill-check
```

Screens depend on the repository interface in `domain/`, never on Supabase directly. Tests override the provider with a fake.

## Team

The main session is PM and tech lead. It's the only one that talks to the owner. Subagents do the work and return short reports; they never ask the owner, commit or push, and put open questions under "Needs owner".

| Agent | Model | Owns |
|---|---|---|
| `product-researcher` | opus | Feature specs in `docs/specs/` |
| `designer` | sonnet | Mobbin research, brief, draft flows, approve pass (`ui-design`) |
| `backend-engineer` | sonnet | Migrations, RLS, repositories, fakes (`new-table`) |
| `flutter-engineer` | sonnet | Screens and widgets from the spec's implementation plan, polish, fixes |
| `qa` | sonnet | analyze, test, break-ui, impeccable audit → punch list |
| `map-keeper` | haiku | App Map renders and status labels (`app-map-update`) |
| `release-docs` | sonnet | Docs after each feature lands |
| `reviewer` | opus | Approves or blocks each change before it lands; runs in the Land workflow |
| `second-reviewer` | sonnet | Reviews the same change without seeing `reviewer`'s answer; both must approve |

- **Deciding:** `design-principles` says how the owner chooses, `project-goals` what success is, and `/empirical-research` checks a new idea against both before a spec. The owner still decides at every ★.
- **New feature or screen:** `/feature`. Research → spec → mocks → owner picks → the main session writes the spec's implementation plan → backend and Flutter build in parallel → QA → device check → App Map → owner approves → docs.
- **Token use:** the main session does the planning and brainstorming; every agent that writes code runs on Sonnet. Work of about a dozen tool calls or fewer is done in the main session, not an agent. Each agent gets one scoped brief with exact file paths. Full `flutter analyze` and `flutter test` run once, in QA.
- **Small tweak:** `/tweak`.
- **Landing:** `/land`. One commit goes to a `land/` branch; `.github/workflows/land.yml` runs analyze and tests on that exact commit, `reviewer` and `second-reviewer` each judge it without having written it or seeing the other's answer, and only when both approve does `main` move. One change at a time, no merge commits. Only changes under `.github/` still use a pull request, which the owner merges.
- **Loops:** `nightly-fix` takes one bug a night, `weekly-audit` files new ones, `skill-check` tests the skills monthly. An open issue labelled `loops-paused` stops all landings and loops.
- **Specs:** `product-researcher` drafts `docs/specs/<module>-<feature>.md`. The main session settles its open questions with the owner and adds the implementation plan. `release-docs` deletes it after the feature ships.

## Commands

```bash
# Emulator (Flutter doesn't list it; call it directly). Add -no-snapshot-load if boot hangs.
"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd viOS

flutter run --dart-define-from-file=env/dev.json   # or F5 "viOS (dev)" in VS Code
flutter analyze                                     # must be clean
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
- Schema changes go in `supabase/migrations/` as SQL (`supabase migration new <name>`). Never hand-edit the schema in the dashboard.

### UI
- Follow `DESIGN.md`. In short:
  - There's no single app colour. Each module has its own: Finance is cobalt, Fitness is recording red (and uses no blue).
  - Data screens are night screens: black. Finance uses `AppTheme.night()` with at most one cobalt surface (a `CobaltCard` or the `CobaltField`; the finance tabs have none). Fitness uses `AppTheme.fitness()` and has no cobalt.
  - Login is plain black, with `AppTheme.login()`. Themes are applied per route in `app_router.dart`.
  - Playfair Display for titles. Geist for everything else, including every number.
  - One primary action per screen, in paper white on night.
  - Paper white is the only white. Cobalt is a fill, never text.
  - Seal red for errors and over-limit, teal for income and positive change.
- Use `Theme.of(context)` colours (or `NightColors` / `ChartColors` / `AppColors`), the `TextTheme` roles and `Motion` tokens. No raw hex, ad-hoc font sizes or one-off durations in screens.
- Amounts use tabular digits. Never truncate a number.
- Respect reduced motion (`Motion.reduced(context)`): keep fades, drop movement.
- Error messages say what happened and what to do. Never show raw server or developer text.
- New colours or type go into `DESIGN.md` first, then into the Flutter theme.

### Design tools
- **Mobbin MCP:** inspiration from real apps. Save picks to one collection per module.
- **Mockups canvas** (claude.ai Artifact, https://claude.ai/artifact/TB3WtE3p3zSQwAmKWx3EAi): the one Design canvas for the whole app. The App Map has its own page, and each feature in progress gets a page for its mocks, in one left-aligned column of rows. Artboards are 390×844 and use `DESIGN.md` values. Make an artboard interactive when a gesture or flow needs trying.
- **`impeccable`:** brief, critique, audit, `DESIGN.md`.
- **Emil's skills:** `emil-design-eng` (polish), `break-ui` (worst-case data), `prototype` (feel motion or gestures), `animate` / `review-animations` (motion), `apple-design` (gestures, sheets).
- **`dataviz`:** any chart, total tile or breakdown.

### The App Map
- One board per module (Finance, Split, Fitness, …), side by side at the top of the canvas. It shows every screen with numbered rings on what you tap, plus an arrow with the same number to the screen that tap opens.
- Pictures are real renders, never drawings, from `flutter test dev/screens_test.dart`. It walks the app with fake data at 390×844 and writes each PNG and its ring positions to `build/screens/`. Add every new screen or tap to that test.
- When the owner approves a mock, add it to the map straight away, marked "Approved, not built".
- When a screen ships, or any shipped screen or route changes visibly (colour, theme, type, spacing, copy, icons), re-render the screens it touches and replace them on the map. A theme change means re-rendering every screen. A change isn't done until the map matches the app.

### Mockups
- Draw flows, never just a row of screens: a start, arrows labelled with what you tap, branches for alternatives, and shared steps drawn once.
- Artboard titles carry a status: `· Draft`, `· Approved` or `· Shipped Mon YYYY`.
- Each round of options gets its own titled row on the feature's page. After the owner picks one, remove the rest.
- The owner edits the canvas too. Re-read before changing it and keep their edits.
- The mock is the source of truth until a screen ships. After that, the app is.

### UI workflow
Report what each step found before calling a change done. If a step can't run, say so.

**New screens, or any screen that shows data** (amounts, lists, totals, names):
1. **Ask** what the owner wants to see, one question at a time.
2. **Research** 3–6 Mobbin screens that solve the same problem.
3. **Brief** with `impeccable`, following `DESIGN.md`.
4. **Mock** 2–3 versions as `· Draft` flows on the feature's own canvas page, with realistic and worst-case-ish data.
5. **Owner picks one.** `impeccable` critiques it and you fix the mock. Rename it `· Approved`, remove the others and add it to the App Map.
6. **Prototype** with `prototype` only if motion or gestures need to be felt. Throw it away after.
7. **Build** in Flutter from the approved mock. Read values from the artboard source (never a screenshot) and map them to theme tokens. Charts follow `dataviz`.
8. **Polish** with `emil-design-eng`. For motion, build it with `animate` and check it with `review-animations`.
9. **Harden:** run `break-ui` (worst-case data, empty and error states, 320dp width, 200% text; keep the fixtures or tests), then `impeccable audit`. Fix what they flag.
10. **Verify on a device:** the owner's phone over wireless adb (`flutter run -d <device>`; it updates in place) or the emulator. Screenshot with `adb exec-out screencap -p > shot.png`. Check 130% font (`adb shell settings put system font_scale 1.3`, then restore `1.0`). Do a pass with Accessibility Scanner and one with TalkBack. Use DevTools if anything stutters.
11. **Close out:** rename the artboard `· Shipped Mon YYYY`, swap its App Map screens for real renders, and update `DESIGN.md` if the screen added a pattern.

**Small tweaks** (spacing, colour, copy, one widget on an existing screen): steps 8 and 10. If the change is visible, re-render the affected screens and update the App Map.

### Code style
- Match the surrounding code: Riverpod providers sit next to their implementation, and small private widgets stay in the same file.
- Comments only where the why isn't obvious.
- `dart format` before finishing.
