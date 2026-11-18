# AGENTS.md

viOS is a personal Android app for one user (the owner). Finance tracker first, then gym, running and other day-to-day modules. Read `README.md` for setup, `PRODUCT.md` for product context and `DESIGN.md` before touching any UI.

## Working with the owner

- Keep answers short and direct. No walls of text.
- Ask one question at a time.
- Before designing tables or screens for a module, ask what the owner actually wants to see. Don't guess.
- Commit only when asked. Branch off `main` first, then fast-forward merge when the owner approves.

## Stack

- Flutter + Supabase (Postgres + Auth), Riverpod 3, go_router.
- Distributed as a sideloaded release APK. Android only.
- Email/password auth; sign-ups are disabled in Supabase.

## Layout

```
lib/
  main.dart                Supabase init, ProviderScope
  app.dart                 MaterialApp.router (night and cobalt themes per route)
  core/
    env.dart               compile-time config from env/dev.json
    router/app_router.dart routes + authRedirect (pure, unit-tested)
    supabase/              supabaseClientProvider
    theme/app_theme.dart   AppColors, AppFonts, the whole theme
    theme/motion.dart      shared curves and durations
    widgets/               shared widgets (LedgerSeal)
  features/<module>/
    domain/                repository interfaces, models
    data/                  Supabase implementations + providers
    presentation/          screens and widgets
dev/                       dev-only entry points (never shipped)
supabase/migrations/       schema as SQL
```

Screens depend on the repository interface in `domain/`, never on Supabase directly. Tests override the provider with a fake (see `test/fake_auth_repository.dart`).

## Commands

```bash
# Emulator (Flutter doesn't list it; call it directly). Add -no-snapshot-load if boot hangs.
"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd viOS

flutter run --dart-define-from-file=env/dev.json   # or F5 "viOS (dev)" in VS Code
flutter analyze                                     # must be clean
flutter test                                        # must pass
flutter run -t dev/break_ui_login.dart              # login worst-case harness
```

## Rules

### Security
- Only the Supabase **publishable** key goes in the app. Never the secret or `service_role` key.
- `env/*.json` is gitignored. Never commit it or print its contents.
- Every table gets row-level security, scoped to `auth.uid()`, even though there is one user.

### Database
- Schema changes go in `supabase/migrations/` as SQL (`supabase migration new <name>`). Never hand-edit the schema in the dashboard.

### UI
- Follow `DESIGN.md`. In short: screens that hold data (finance, later gym and runs) are night screens, black with at most one cobalt surface (a `CobaltCard` or the `CobaltField`; the finance tabs have none), with `AppTheme.night()`; login is full cobalt with `AppTheme.cobalt()`. Both are applied per route in `app_router.dart`. Playfair Display for titles, Geist for everything else and every number. One primary action per screen, in paper white on night. Paper white is the only white; cobalt is a fill, never text. Seal red for errors and over-limit, teal for income and positive change.
- Use `Theme.of(context)` colours (or `NightColors` / `ChartColors` / `AppColors`), the `TextTheme` roles and `Motion` tokens. No raw hex, ad-hoc font sizes or one-off durations in screens.
- Amounts use the bundled fonts' tabular digits; never truncate numbers.
- Respect reduced motion (`Motion.reduced(context)`): keep fades, drop movement.
- Error messages say what happened and what to do. Never show raw server or developer text.

### Design tools
- **Mobbin MCP:** inspiration from real apps. Save picks to a collection per module.
- **claude.ai Artifacts:** one Design canvas for the whole app, the mockups canvas (https://claude.ai/artifact/TB3WtE3p3zSQwAmKWx3EAi). The **App Map** sits at the top. Mock rows go underneath it in one left-aligned column. Mock artboards are phone-sized (390×844) and built from `DESIGN.md` values. Make one interactive when a gesture or flow needs trying. Paper MCP is no longer used.
- **`impeccable`:** brief, critique, audit, `DESIGN.md`.
- **Emil's skills:** `emil-design-eng` (polish), `break-ui` (worst-case data), `prototype` (compare how motion or gestures feel), `animate` / `review-animations` (motion), `apple-design` (gestures, sheets).
- **`dataviz`:** any chart, total tile or breakdown.

### The App Map
- The App Map is one board per module (Finance, Split, Fitness, and more as they arrive), placed side by side at the top of the mockups canvas. It shows every screen as it really is, with numbered rings on what you tap and an arrow with the same number to the screen it opens.
- Its pictures are real renders, never drawings. `flutter test dev/screens_test.dart` walks the app with fake data at 390×844 and writes each screen's PNG, plus where each ring goes, to `build/screens/`. Add any new screen or tap to that test.
- Keep it current. When the owner approves a mock, add it to the App Map straight away, with its screens marked "Approved, not built". When the screen ships, or any shipped screen or route changes, replace those mock screens with real renders. Any visible change counts, small ones included: colours, theme, type, spacing, copy, icons. Re-render every screen it touches, and every screen when the change is to the theme. A change isn't closed out until the App Map matches the app.

### Mockup conventions
- Mocks are drawn as flows, never just side by side: a start, arrows labelled with what you tap, branches for alternatives, and shared steps drawn once. Someone should understand the flow from the picture without reading.
- Artboard titles carry a status: `· Draft` (mocked), `· Approved` (owner picked it), `· Shipped Mon YYYY` (in the app).
- Each round of options gets its own titled row under the App Map. Once the owner picks one, remove the versions they didn't pick.
- The owner edits the canvas too: re-read a file before changing it, and keep their edits.
- The mock is the source of truth until a screen ships; after that the app is.
- New colours or type start in `DESIGN.md`, then go into the Flutter theme.

### UI changes: required workflow
Report what each step found before calling the change done.

**New screens, or any screen that shows data** (amounts, lists, totals, names):
1. **Ask** the owner what they want to see, one question at a time.
2. **Research** 3–6 Mobbin screens that solve the same problem.
3. **Brief with `impeccable`,** following `DESIGN.md`.
4. **Mock 2–3 versions** under the App Map as `· Draft` flows with arrows, using realistic and worst-case-ish data.
5. **Owner picks one;** `impeccable` critiques it and the mock is fixed. Rename it `· Approved`, remove the versions the owner didn't pick, and add it to the App Map as "Approved, not built".
6. **Prototype** with `prototype` only if motion or gestures need to be felt. Throw it away after.
7. **Build** in Flutter from the approved mock, reading its values from the artboard's source (never from a screenshot) and mapping them to theme tokens. Charts follow `dataviz`.
8. **Polish with `emil-design-eng`;** if there is motion, build it with `animate` and check it with `review-animations`.
9. **Harden:** `break-ui` (worst-case data, empty and error states, 320dp width, 200% text; keep the fixtures or tests), then `impeccable audit`. Fix what they flag.
10. **Verify on a device:** the owner's phone over wireless adb (`flutter run -d <device>`; it's already signed with the same debug key, so it updates in place), or the emulator. Screenshot with `adb exec-out screencap -p > shot.png`, check 130% font with `adb shell settings put system font_scale 1.3` (restore `1.0` after), run Accessibility Scanner and a TalkBack pass, and Flutter DevTools if anything stutters.
11. **Close out:** rename the artboard `· Shipped Mon YYYY`, swap its App Map screens for real renders from `dev/screens_test.dart`, and update `DESIGN.md` if the screen added a pattern.

**Small tweaks** (spacing, colour, copy, one widget on an existing screen): steps 8 and 10. If the change is visible, re-render the affected screens and update the App Map.

Also run `impeccable audit` across the app before building a release APK.

### Code style
- Match the surrounding code: Riverpod providers next to their implementation, small private widgets in the same file.
- Comments only where the why isn't obvious. Don't add one that repeats a name or describes what the code plainly does.
- `dart format` before finishing.
