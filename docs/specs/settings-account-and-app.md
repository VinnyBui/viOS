# Settings: account and app

## Why
Settings now has its own screen, so it should hold the things a settings page normally holds. Today it has the wallet payments row, a full privacy explanation that is always open, and Sign out. Who is signed in only shows in the module sidebar, as an email chip. Each person (the owner and each sibling) should be able to see and edit their own account details, pick which module opens first, and check which version they're running.

## What the owner wants to see
- A **profile card** at the top of Settings: a round avatar with an initial, the nickname, and the email under it. The whole card can be tapped.
- Tapping the card opens a **bottom sheet to edit the nickname**. The sheet uses the sidebar's edge: `NightColors.card` fill, 24px corners on the open (top) edge, and a 1px rim of ink at 16% over card.
- The **sidebar loses its email chip**. Its bottom row keeps only the gear.
- The **wallet privacy text** (Reads / Ignores / Sends) moves into a sheet opened by a "How it works" link on the wallet row. The row itself still opens Android's Notification access page, because apps can't grant that access themselves.
- New this round: **Open on** (Finance or Fitness, per user) and **Version** with a **Check for updates** link to the latest GitHub Release.

## Data
No new table and no migration. Every value belongs to the signed-in user.

| Setting | Stored in | Key / source | Why |
|---|---|---|---|
| Nickname | Supabase Auth `user_metadata` | `display_name` (string, trimmed, 1–40 characters; removed when cleared) | The owner's choice. It belongs to the account, so it follows the user to a new phone. It's already in the cached session, so it reads offline and without a fetch. The Supabase dashboard's Users list also shows `display_name`, so the owner can see who is who. |
| Open on | Supabase Auth `user_metadata` | `home_module`: `finance` or `fitness`. Missing means `finance`. | (my call) Same reasons: it's per account, survives a reinstall, and the router can read it synchronously from `currentUser` at launch and at sign-in. Local prefs would need keys per user id and would reset on a new phone. |
| Email | Auth user | `currentUser.email` | Read-only here. Changing it is out of scope. |
| Version | The APK | `versionName` and `versionCode` via `package_info_plus` (new dependency) | (my call) CI sets them from `pubspec.yaml` and `100 + run number`, which match the Release title "viOS 1.0.0 (build 142)". A compile-time define would duplicate that. |
| Releases link | Constant | `https://github.com/VinnyBui/viOS/releases/latest`, opened with `url_launcher` (new dependency) in the browser | The repo is public, and the link is app config, not user data. |

**Who sees what:** `user_metadata` is visible only to that user's session and to the project admin in the dashboard. Users can write their own metadata, so it must **never** be used in RLS or for any permission. Nothing is shared between users this round.

**AuthRepository** (the domain interface) needs to expose:
- the display name and home module,
- a stream that fires when the user changes (`userUpdated`), so the card refreshes after a save,
- `updateDisplayName` and `updateHomeModule`.

Each of these throws `AuthFailure` with fixed, user-facing copy. It must never pass server text through, unlike `_cap` in sign-in. The fake in `test/` mirrors all of this.

## Screens and flow

### Settings, top to bottom (my call)
1. **Profile card**
2. **App:** Open on
3. **Finance:** the wallet row, the status card when access is on, and "How it works"
4. **Account:** Sign out
5. **About:** Version and Check for updates

Settings keeps the theme of the module it was opened from (today's router behaviour). The page has no cobalt surface. Each sheet has one primary action, in paper white.

### 1. Profile card
- **Content:** an avatar circle in ink with the first grapheme of the nickname, uppercased. With no nickname it uses the email's first grapheme. Beside it are the nickname (`titleMedium`) and the email (`bodyMedium`, muted).
- **No nickname:** the name line reads "Add a nickname" in muted ink (see Q1).
- **Worst case:**
  - A 40-character nickname wraps to two lines at most, then ends with an ellipsis.
  - The email always wraps in full and the domain is never cut, as in today's sidebar chip.
  - It must hold at 320dp width and at 200% text.
- **Loading:** none. The values come from the cached session.
- **Offline:** shows normally.
- **TalkBack:** "Anna, anna@example.com, edit nickname", or "No nickname, anna@example.com, add a nickname".

### Nickname sheet
- Uses the sidebar edge described above, with a drag handle and the `headline-small` title "Nickname".
- One text field, pre-filled and focused, with the keyboard up. It shows a 40-character counter only near the limit. The primary button is **Save**, with a soft **Cancel** under it.
- **Save:**
  - Trim the text. An empty value removes `display_name`.
  - While saving, the button shows progress and can't be tapped again.
  - On success the sheet closes and the card updates. There is no snackbar (principle 3).
- **Errors:** the error shows inline under the field in seal red, the sheet stays open and the text is kept.
  - Offline: "No connection. Check your internet and try again."
  - Timeout: "Supabase didn't respond. Try again."
- If the session has expired, the router's existing redirect sends the user to login.

### 2. Open on
- **Row:** "Open on", with the current module ("Finance" or "Fitness") under it as the value. Tapping it opens a small sheet with the same edge and two rows, styled like the month sheet: the picked row is filled `night-rule` with a teal check.
- **Picking:** gives a selection haptic, saves, and closes after `Motion.picked`.
- **Saving:** optimistic. On failure the value goes back to what it was and the error snackbar says "Couldn't save. Check your connection and try again."
- **Router:**
  - Two places choose where the app lands, and both use the user's home: `authRedirect`'s signed-in-on-login case and `initialLocation` on a cold start while signed in. Both pass a home route, `AppModule.<home>.route`, into `authRedirect`, which stays pure and unit-tested.
  - The setting does not affect resuming from the background, sidebar switching, or deep links such as `/finance/add` or wallet flows.
  - Changing it doesn't navigate anywhere. It takes effect on the next launch or sign-in. The row's subtitle can say "Next time viOS opens".
- A missing or unknown value means Finance.

### 3. Finance: wallet payments
- The row is unchanged (title, On/Off, switch). It adds a **"How it works"** text link, a `labelLarge` link row under the wallet row rather than inside it, so the two have separate touch targets of at least 48dp.
- **When access is off, tapping the row** first opens the How it works sheet (my call):
  - It shows the Reads / Ignores / Sends rows and the line "Android will say viOS can read all notifications…".
  - Its primary action is **Open Android settings**, which closes the sheet and opens Notification access.
  - This replaces the inline explainer, so the jump out of the app isn't a surprise.
- **When access is on, tapping the row** goes straight to Android's page, to turn it off.
- The "How it works" link always opens the same sheet. When access is on, its primary action is **Done**.
- **Status card:** stays inline when access is on, unchanged.
- **Unavailable:** today's seal-red line stays, and the link still opens the sheet with **Done**.
- **Loading:** the section stays hidden until access is known (as today).

### 4. Account
- **Sign out row:** unchanged, and it moves into this section.

### 5. About
- **Version row:** `Version 1.0.0 (build 142)` in tabular digits, never truncated. The row isn't tappable. While `package_info_plus` loads, the row is left out (no skeleton).
- **Check for updates row:** a trailing outward-arrow icon. It opens the latest-release URL in the browser, where Obtainium or a manual download takes over. If no browser can open it, the snackbar says "Couldn't open the browser."

### Sidebar change
- Remove `_Account` and the `currentEmail` watch from `module_sidebar.dart`. The bottom row holds only `_SettingsButton`, left-aligned, and its comment should stop mentioning the account.
- Re-render the sidebar on the App Map.

### Shared sheet edge
- All three Settings sheets use the sidebar's edge: 24px top corners and the 1px ink rim. `DESIGN.md` currently says sheets are 14px and that only the sidebar has 24px corners. It needs a line added before the build (see Q4).

## Out of scope
- Currency, budget start day, reminders, CSV export, units, haptics, a reduced-motion toggle, licences.
- Changing the email.
- An avatar photo.
- Account deletion.
- Change password (owner dropped it, 2026-12-17) and forgot-password or reset by email.
- An in-app update download or install.
- Showing the nickname anywhere but Settings, for example the Split "me" label or other members of a shared group. Showing a nickname to other users needs its own shared-data design.

## Decisions (owner, 2026-12-17)
1. No nickname: the card shows "Add a nickname" in muted ink, initial from the email.
2. Change password: dropped from this round.
3. Check for updates: a plain link to the latest GitHub Release (Obtainium already notifies).
4. Sheet edge: both Settings sheets (Nickname, How it works; Open on became inline radios) use the sidebar edge; other app sheets stay 14px. Add this to DESIGN.md before the build.
5. Open on: follows the account (`user_metadata`).

## Approved design
Source: the mockups canvas, row "Settings · Account and app · Approved" (board `SettingsOptA`, Option A grouped cards, Open on as inline radio rows). The build reads this section, not the canvas. Colours are `NightColors` / `AppColors`; type is `TextTheme` roles (no raw sizes). Mock weights follow DESIGN.md; where the theme differs (for example `titleMedium` is w600 in code, 700 in DESIGN.md) use the role and don't override.

**Supersedes the text above:** Open on has no sheet (inline radios, below); the Settings sheets are two, Nickname and How it works. Wherever the spec says "three sheets" or "Open on sheet", read the two-sheet, inline-radio design.

### Critique findings (fixed in the mock)
- Section labels and the email line were muted ink. Muted is for hints and disabled only: the email is now `AppColors.inkSoft`; the labels use the shipped `SectionLabel` (labelMedium w600, 0.6 tracking, soft ink, uppercase).
- The expanded Open on chevron pointed up. It now points down, as the Budget Icon row does.
- Pure `#fff` in annotation chips replaced by paper white; draft yellow replaced by map grey.
- Checked and fine: no cobalt text or fill, tabular digits on the version, one paper-white primary per sheet, every tap row at least 48dp (smallest is How it works at 52), long email and no-nickname worst case wraps at 200% text, teal only on the radio (an "on" state).

### Screen frame
- Night screen, `NightColors.ground`. 24px side margins. Back arrow: 48x48 target at 8px left, 24px icon, `AppColors.ink`. Title "Settings": `headlineLarge`, padding 8/24/16.
- Order: profile card, **App**, **Finance**, **About**, **Account**. Sections are separated by 24px.
- Section label: `SectionLabel`, padding 0/24/8 (24px side, 8 below).
- Every group is one card: margin 0/24, `NightColors.card`, 14px radius, clipped. Rows inside are divided by a 1px `NightColors.rule` hairline inset 16px from the left. Pressed row: `NightColors.pressed`.
- No cobalt, no red, no shadow.

### Profile card (the first card, one tap target)
- Min height 80, padding 16, gap 16, row layout.
- Avatar: 48px circle, `AppColors.ink` fill, initial in `titleMedium` with `NightColors.ground`. First grapheme of the nickname, else of the email, uppercased.
- Name: `titleMedium`, `AppColors.ink`, at most 2 lines then ellipsis, `overflow-wrap: anywhere`. No nickname: "Add a nickname" in `AppColors.inkMuted` (a hint).
- Email: `bodyMedium`, `AppColors.inkSoft`, always wraps in full.
- Trailing 24px down chevron, `AppColors.inkSoft`. It opens the Nickname sheet.

### App card: Open on
- Row: min height 64, padding 12/16, gap 12. Title "Open on" `bodyLarge` w500 ink; value (Finance or Fitness) `bodySmall` `inkSoft` under it. Trailing 20px chevron `inkSoft`: right when closed, down when open.
- Open: the card grows by two radio rows under the Open on row, with 8px under the last one. Opening and closing use `Motion.disclosure` both ways, row stagger `Motion.disclosureStagger`; reduced motion keeps only the fade (same as the Budget Icon row).
- Radio row: margin 0/8/4/8 (8 each side, 4 below), min height 56, padding 0/12, gap 14, radius 14. Radio 22px circle with a 2px ring (`inkMuted` unpicked), label `bodyLarge`.
- Picked row: fill `NightColors.rule`, label w700, ring and a 10px centre dot in `AppColors.teal`. Unpicked: transparent, ring `AppColors.inkMuted`, label w500.
- Order: Finance, then Fitness. Picking: selection haptic, optimistic save, the card folds shut after `Motion.picked`, the value line reads the new module. Screen readers: the row is a button with an expanded state; the group is a radio group ("Open on"), each row "Finance, selected, radio button".
- Failure: the value goes back and the snackbar says what the spec says.

### Finance card
- Wallet payments row is unchanged: min height 72, padding 16, `titleMedium` title, "On" or "Off" in `bodySmall` `inkMuted`, the 52x32 switch.
- **How it works** link row under a hairline: min height 52, padding 0/16, gap 12; leading 20px info icon `inkSoft`, label `labelLarge` ink (flex 1), trailing 20px chevron `inkSoft`.

### About card
- Version: min height 56, padding 8/16, wraps (label left, value right, 12px gap; the value drops under the label at large text). "Version" `bodyLarge` w500; value `bodyMedium` `inkSoft`, "1.0.0 (build 142)", tabular, never truncated. Not tappable.
- Check for updates: min height 56, padding 12/16, label `bodyLarge` w500 ink, trailing 20px outward-arrow icon `inkSoft`.

### Account card
- Sign out: min height 56, padding 12/16, gap 12, a 20px logout icon `inkSoft`, label `bodyLarge` w500 `inkSoft` (a quiet action). Last on the page.

### Sheet edge (Nickname, How it works)
- Scrim: `NightColors.ground` at 60%.
- Outer fill: `Color.alphaBlend(AppColors.ink.withValues(alpha: 0.16), NightColors.card)` (renders `#3F3E3D`), top corners 24px, with `padding: EdgeInsets.fromLTRB(1, 1, 1, 0)` so it shows as a 1px rim on the left, top and right. This is the same alphaBlend as `_ModuleSidebar` in `lib/core/widgets/module_sidebar.dart`.
- Inner `Material`: `NightColors.card`, top corners 23px, clipped. No bottom corners (the sheet is flush to the bottom).
- Drag handle: 32x4, radius 2, `AppColors.inkMuted`, centred, 8px from the top, then 20px before the title.
- Title: `headlineSmall` (Playfair), ink, padding 0/24/16. Side padding of all content is 24. Bottom padding 24 (on the keyboard sheet, 16 under Cancel).
- One primary action per sheet: full width, 56px, `AppColors.ink` fill, 14px radius, `titleMedium` label in `NightColors.ground`. Secondary is a text button under it with an 8px gap: 48px tall, `labelLarge`, `AppColors.inkSoft`.

### Nickname sheet
- Field: margin 0/24, height 64, fill **`NightColors.rule`** (not `card`: it sits on the card sheet), corners 14px top and 0 bottom, padding 10/16/0. Label `bodySmall` `inkSoft` ("Nickname"), value `bodyLarge` ink, caret and 2px focused underline `AppColors.outline`. Pre-filled, focused, keyboard up.
- 20px between the field and **Save**; **Cancel** (text button) under it.
- Counter only near 40 characters (`bodySmall`, `inkSoft`). Inline error under the field in seal-red `bodySmall`, up to three lines, the sheet stays open.
- Saving: the Save label cross-fades to a 20px spinner; not tappable again.

### How it works sheet
- Three rows (Reads, Ignores, Sends), each: margin 0/24, padding 12/0, gap 12, leading 20px icon `inkSoft`; title `labelLarge` ink; body `bodySmall` `inkSoft`, 2px under the title. Hairline `NightColors.rule` under the first two.
- Under the rows: the Android line, `bodySmall` `inkSoft`, padding 12/24/20.
- Primary: **Open Android settings** (or **Done** when access is on or unavailable). No secondary. 24px below it.

### Worst case checked in the mock
No nickname, a 70-character email, 200% text: the profile name line reads "Add a nickname", the email wraps at any character, the page scrolls, the Version value drops under its label.

### Proposed DESIGN.md wording (the main session edits DESIGN.md)
1. In **Shapes**, change the 14px bullet to: "**14px** on cards, tiles' outer boxes, buttons, the FAB, menu rows and the top corners of fields. Bottom sheets are 14px except **Settings sheets**, which use the sidebar's edge." Change the 24px bullet to: "**24px** on the module sidebar's right corners and on the top corners of Settings sheets."
2. In **Sheets**, add: "**Settings sheets** (Nickname, How it works) take the sidebar's edge: `night-card` fill, 24px top corners, and a 1px rim of `ink` at 16% blended over `night-card` (the same `alphaBlend` as the sidebar). Fields on them are filled `night-rule`, not `night-card`. Other sheets stay 14px."
3. In **Overview** key characteristics, change "14px rounded corners for cards, buttons and sheets" to "14px for cards, buttons and most sheets" and keep "The module sidebar alone has 24px corners" as "The module sidebar and Settings sheets have 24px corners".
4. Add a **Settings (Dec 2026)** component entry: "Grouped cards on night: a profile card (avatar, nickname, email, down chevron) opening a Nickname sheet; App, Finance, About and Account as one `night-card` per section under a `SectionLabel`. Open on opens in place as two radio rows under its row (picked row `night-rule`, teal radio, `Motion.disclosure`); no sheet. The Version row is plain text, never tappable."
5. In **Do's and don'ts**, no change.

## Implementation plan
Branch `settings-profile`. No migration, no new table. Flutter SDK in the cloud sandbox: `/home/claude/flutter-sdk/bin/flutter`; restore `pubspec.lock` from git after any flutter command unless deps changed on purpose.

**Already done by the main session (don't redo):**
- `lib/features/auth/domain/auth_repository.dart`: `displayName`, `setDisplayName(String)`, `HomeModule` enum (`finance`, `fitness`, `fromName`), `homeModule`, `setHomeModule(HomeModule)`.
- `lib/features/auth/data/supabase_auth_repository.dart`: `displayName` / `setDisplayName` via `user_metadata.display_name`, and `displayNameProvider` (`DisplayNameNotifier`, `save(String)`).
- `test/fake_auth_repository.dart`: `nickname`, `home`, `saveFailWith`.
- `homeModuleProvider` (`HomeModuleNotifier`, optimistic `save` with rollback) and a first `homeModule` / `setHomeModule` (no error mapping yet, marked TODO).
- `lib/features/settings/data/app_info.dart`: `releasesUrl`, `appVersionProvider`, `openUrlProvider`; deps `package_info_plus` and `url_launcher` added to pubspec (lock updated).

### Part 1 — backend-engineer (data, router, app info)
1. `supabase_auth_repository.dart`:
   - `homeModule` reads `user_metadata['home_module']` via `HomeModule.fromName`; `setHomeModule` writes `{'home_module': module.name}` with `updateUser`, same timeout and error mapping as `setDisplayName`. Fixed copy only, never server text: offline → existing `_offline`; anything else → "Couldn't save. Try again."
   - Unify the two `setX` methods through one private `_updateMetadata(Map)` helper.
2. Tests `test/features/auth/supabase_auth_repository_test.dart`: with the existing `MockClient` pattern, a signed-in `GoTrueClient` (set a session) saving the name and home module sends `data: {display_name|home_module: …}`; offline and 5xx map to the fixed copy. Notifier tests with `FakeAuthRepository` in `test/features/auth/profile_providers_test.dart`: save updates state; failed home save rolls back.
3. Router `lib/core/router/app_router.dart`:
   - `authRedirect({required bool isSignedIn, required String location, String home = Routes.finance})`: signed in on login → `home`. Update the doc comment.
   - Add `String homeRoute(HomeModule m)` (finance → `Routes.finance`, fitness → `Routes.fitness`) next to it.
   - In `routerProvider`: `initialLocation: homeRoute(auth.homeModule)` and pass `home: homeRoute(auth.homeModule)` in `redirect`. Read from `auth` at call time, so a fresh sign-in picks up that account's choice. Don't make the router rebuild when it changes.
   - Tests in `test/core/router/auth_redirect_test.dart`: signed in on login with `home: Routes.fitness` → fitness; default stays finance.
4. App info is written. Only add the `<queries>` intent for `android.intent.action.VIEW` with the `https` scheme to `android/app/src/main/AndroidManifest.xml` if not present.
5. Run `flutter analyze` on touched files and only the tests above. `dart format`.

### Part 2 — flutter-engineer (UI), against the interface and fake
Read `## Approved design` above for every value; use tokens only.
1. `DESIGN.md`: apply the five "Proposed DESIGN.md wording" items verbatim (before writing UI).
2. `lib/core/widgets/settings_sheet.dart` (new, shared): `showSettingsSheet<T>(context, builder)` with the sheet edge, scrim, drag handle, keyboard inset, `Motion` tokens, reduced motion; plus `SettingsSheetPrimary` (56px paper-white button with a saving spinner cross-fade) and `SettingsSheetSecondary` (text button). Model it on the existing sheets (grep `showModalBottomSheet`, e.g. Split's `_NameSheet`, Fitness `tag_sheet`) and `_ModuleSidebar`'s rim in `lib/core/widgets/module_sidebar.dart`.
3. `lib/features/settings/presentation/settings_screen.dart`: rebuild to the approved order: profile card, App (Open on), Finance (wallet row + How it works), About (Version, Check for updates), Account (Sign out, last). Small private widgets stay in this file; split the sheets into `nickname_sheet.dart` and `how_it_works_sheet.dart` beside it if the file passes ~700 lines.
   - Profile card → Nickname sheet (field `NightColors.rule`, max 40, words capitalisation, Save + Cancel, inline seal error with the `AuthFailure` message, blank clears). Uses `displayNameProvider` and `authRepositoryProvider.currentEmail`.
   - Open on: inline radio disclosure exactly as specified, `homeModuleProvider.save`, on failure snackbar "Couldn't save. Try again." and the value reverts. Reuse the Budget Icon row's disclosure pattern (grep `Motion.disclosure` in `lib/features/finance/presentation/budget_screen.dart`).
   - Finance: wallet row unchanged (still opens Android's page when access is on; when off, tapping it opens the How it works sheet whose primary is "Open Android settings"). Inline PRIVACY block removed; its three rows and the Android line move into the How it works sheet. Status card stays inline.
   - About: Version from `appVersionProvider` (row hidden while loading or on error), Check for updates via `openUrlProvider(Uri.parse(releasesUrl))`; false → snackbar "Couldn't open the browser."
   - Sign out also invalidates `displayNameProvider` and `homeModuleProvider`.
4. `lib/core/widgets/module_sidebar.dart`: remove `_Account` and the email watch; bottom row is only `_SettingsButton`, left-aligned; fix its doc comment.
5. Tests: `test/features/settings/settings_screen_test.dart` (new): card with nickname / "Add a nickname"; saving in the sheet updates the card; blank clears; save failure shows the error and keeps the sheet; Open on expands, picking Fitness saves and folds; How it works opens from the link; version row shows the overridden version; check for updates calls the overridden opener; Sign out is the last row. Override `appVersionProvider` and `openUrlProvider`. Update `test/widget_test.dart` and `test/features/finance/wallet_screens_test.dart` where they expected the sidebar email or the inline privacy block. Add a worst-case test (no nickname, 70-char email, 320dp, 200% text, no overflow).
6. `dev/screens_test.dart`: Settings (rings on profile card, Open on, How it works, Check for updates), Settings with Open on expanded, Nickname sheet, How it works sheet, and the sidebar.
7. `dart format`, `flutter analyze` on touched files, run only the tests you touched.
