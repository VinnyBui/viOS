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
  app.dart                 MaterialApp.router (indigo theme; paper per route)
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
- Follow `DESIGN.md`. In short: two kinds of screen. Shell screens (settings) are full #231942 indigo with `AppTheme.dark()`; login is a plain white sheet in `AppTheme.paper()`; screens that hold data (finance, gym, runs) are kakeibo paper under an indigo band with `AppTheme.paper()`, applied per route in `app_router.dart`. Shippori Mincho for headings, Zen Kaku Gothic New for everything else. One primary action per screen: black on indigo, indigo on paper. Gold is an accent (cursor, selection, highlights), never a button fill. Seal red for errors and over-limit, teal for income and positive change.
- Use `Theme.of(context)` colours (or `AppColors` / `PaperColors`), the `TextTheme` roles and `Motion` tokens. No raw hex, ad-hoc font sizes or one-off durations in screens.
- Amounts use the bundled fonts' tabular digits; never truncate numbers.
- Respect reduced motion (`Motion.reduced(context)`): keep fades, drop movement.
- Error messages say what happened and what to do. Never show raw server or developer text.

### Design tools
- **Mobbin MCP:** inspiration from real apps. Save picks to a collection per module.
- **Paper MCP** (file "viOS"): mockups. A Foundations page (colours, type) plus one page per module. Colours, fonts, spacing and radii are Paper tokens mirrored from `DESIGN.md`; use them, not raw hex.
- **`impeccable`:** brief, critique, audit, `DESIGN.md`.
- **Emil's skills:** `emil-design-eng` (polish), `break-ui` (worst-case data), `prototype` (compare how motion or gestures feel), `animate` / `review-animations` (motion), `apple-design` (gestures, sheets).
- **`dataviz`:** any chart, total tile or breakdown.

### Paper conventions
- Artboard names carry a status: `· Draft` (mocked), `· Approved` (owner picked it), `· Shipped Mon YYYY` (in the app).
- Finals sit in the top row of the module page; alternatives stay below it. Don't delete them.
- Paper is the source of truth until a screen ships; after that the app is. When a shipped screen changes visibly, update its frame or note the date.
- New colours or type start in `DESIGN.md`, then go into the Paper tokens and the Flutter theme.

### UI changes: required workflow
Report what each step found before calling the change done.

**New screens, or any screen that shows data** (amounts, lists, totals, names):
1. **Ask** the owner what they want to see, one question at a time.
2. **Research** 5–10 Mobbin screens that solve the same problem.
3. **Brief with `impeccable`,** following `DESIGN.md`.
4. **Mock 2–3 versions** on the module's Paper page as `· Draft`, with realistic and worst-case-ish data.
5. **Owner picks one;** `impeccable` critiques it and the mock is fixed. Rename it `· Approved`.
6. **Prototype** with `prototype` only if motion or gestures need to be felt. Throw it away after.
7. **Build** in Flutter from the Paper design (`get_jsx` / `get_computed_styles` for values, never screenshots), using theme tokens. Charts follow `dataviz`.
8. **Polish with `emil-design-eng`;** if there is motion, build it with `animate` and check it with `review-animations`.
9. **Harden:** `break-ui` (worst-case data, empty and error states, 320dp width, 200% text; keep the fixtures or tests), then `impeccable audit`. Fix what they flag.
10. **Verify on the emulator:** screenshot with `adb exec-out screencap -p > shot.png`, check 130% font with `adb shell settings put system font_scale 1.3` (restore `1.0` after), run Accessibility Scanner and a TalkBack pass, and Flutter DevTools if anything stutters.
11. **Close out:** rename the Paper frame `· Shipped Mon YYYY` and update `DESIGN.md` if the screen added a pattern.

**Small tweaks** (spacing, colour, copy, one widget on an existing screen): steps 8 and 10, then update the shipped Paper frame if the change is visible.

Also run `impeccable audit` across the app before building a release APK.

### Code style
- Match the surrounding code: Riverpod providers next to their implementation, small private widgets in the same file, comments only where the why isn't obvious.
- `dart format` before finishing.
