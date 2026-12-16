# Wallet auto-add

## Why
After each tap-to-pay purchase, Google Wallet (and sometimes Samsung Wallet) posts a notification with the amount and the place. Today the user has to open viOS, look back at that notification and type the entry in by hand. Logging should take seconds or it won't happen (PRODUCT.md principle 1), and here it can take no seconds at all.

What's already built on this branch (data layer only, no UI):
- `WalletNotificationListener.kt` keeps only Google Wallet and Samsung Wallet notifications in a private on-phone inbox and drops everything else. Android has no way to grant notification access for one app only; the filtering happens in viOS's own code.
- `MethodChannel('vios/wallet')`: `pending`, `remove`, `hasAccess`, `openAccessSettings`.
- `wallet_payment.dart` reads the amount, place and day, and skips declines, refunds, cash back, transfers and offers.
- `WalletImporter` / `WalletSync`: when Finance opens or the app comes back to the front, waiting payments become transactions (location = place, note = "From Google Wallet", category = where the user last filed that place if it's still in the month's plan, else the misc expense, else the first expense). With no budget for that month, or offline, they wait. `transactions.wallet_key` with unique `(user_id, wallet_key)` stops double entries.
- Known limit: entries appear the next time viOS is opened, not when the notification arrives.

What's missing is everything the user sees: turning it on, knowing it works, turning it off, telling auto-added entries apart and fixing the ones it got wrong.

## What the owner wants to see
"viOS will have access to only the Samsung Wallet and Google Wallet notifications, and when it shows a transaction, the app will automatically pick it up and add that entry into my finance app without me having to do anything."

So by default: no confirm step, no inbox to clear. The user's only job is to re-file the occasional wrong category or fix an amount.

### How other apps do it
- **Wallet by BudgetBakers** (Google Pay notifications): off by default. A dedicated setup screen says why the permission is needed, then sends the user to the system page. Privacy text: it reads no other app's notifications, and notification content never leaves the device. Entries go into a separate "Google Pay" account. [support.budgetbakers.com](https://support.budgetbakers.com/hc/en-us/articles/27357560590098-Notification-Access-Permission)
- **Bluecoins**: the user grants notification access, picks which bank apps to listen to and which account each one feeds. Each match becomes a **draft** the user checks before saving. If the app can't read a notification, it shows the raw text so the user can add a rule. [bluecoinsapp.com](https://new.bluecoinsapp.com/guide/bank-notifications/)
- **Cashew**: "Notification (and SMS) scanning" adds a transaction from another app's notification. Setup and review aren't documented. [cashewapp.web.app/faq](https://cashewapp.web.app/faq.html)

The pattern: opt-in, one setup screen that explains first and then hands off to Android's own page, and a promise about what's read and where it goes. The apps split on review: drafts (Bluecoins) or added straight away (BudgetBakers). The owner asked for straight away.

## Data
- **No new table.** `transactions.wallet_key` (already migrated) marks an auto-added entry; it's null for anything typed by hand. RLS stays as it is: rows are `user_id = auth.uid()`.
- **`Transaction` gains `wallet`**: which wallet added it (Google or Samsung), read from the `wallet_key` prefix (`google:…`, `samsung:…`), or null. `supabase_finance_repository.dart` selects `wallet_key` for this. (my call)
- **Note stays empty** on auto-added entries instead of "From Google Wallet". The wallet mark (below) shows where the entry came from, and the note stays free for the user's own words. Change `SupabaseWalletPaymentRepository.add` to stop writing the note. (my call; small change to built code)
- **On the phone only** (Android prefs, never synced): the inbox (already there), the time of the last successful sync and how many it added, and how many payments are waiting and why (no budget for that month, offline). The status line below reads from these. (my call)
- **Per user, per phone.** Notification access is granted to the app on a phone, but the entries belong to whoever is signed in. To stop one person's payments landing in another person's account:
  - On sign-out, empty the inbox. (my call)
  - The listener collects nothing while nobody is signed in. (my call)
- **Inbox age limit:** drop waiting payments older than 60 days so a phone that hasn't opened viOS in months doesn't backfill old purchases into closed months. (my call; see open question 6)
- **Currency:** the parser reads only `$` amounts, which matches `formatMoney` today. A user whose wallet shows another currency gets nothing added (it's skipped, not mis-read). Per-user currency is a separate piece of work. Note this in the setup screen's small print only if per-user currency lands first. (my call)

## Screens and flow

### Where it lives
There's no settings screen in Finance today. The setting needs a home the user can find again to check it's working or to turn it off. Options are in open question 2. Below, "the Wallet payments screen" means wherever that lands.

### Turning it on
1. The user opens the Wallet payments screen. Its title is "Add wallet payments automatically". Under it, two or three short lines:
   - what it reads: only Google Wallet and Samsung Wallet payment notifications
   - what it ignores: every other notification, which viOS drops without reading or keeping it
   - where data goes: the amount, place and day become an entry in your Finance, and nothing else leaves the phone
2. One primary button: **Turn on**. It opens Android's Notification access page for viOS (`openAccessSettings`). That page shows Android's own generic warning that the app "can read all notifications". The screen should say so before the hand-off so the warning isn't a surprise: "Android will say viOS can read all notifications. viOS ignores everything but your wallet." (my call)
3. Back in viOS, the screen checks `hasAccess` and shows the On state. If access still isn't granted, the screen stays as it was, with no error. (my call)

No prompt or card elsewhere in the app asks the user to turn it on (principle 3: no ceremony). (my call; see open question 2)

### Seeing it work (On state)
- A status line, newest first:
  - "Added 3 payments today · last at 2:14 PM"
  - "Nothing yet. Your next wallet payment shows up here."
  - "2 payments waiting: set up December's budget to add them." This line has a link to Budget.
  - "2 payments waiting: they'll be added when you're back online."
- A line for which wallets count: "Google Wallet, Samsung Wallet". There's no per-wallet toggle. (my call)
- **Turn off** (secondary). It opens the same Android page; Android's toggle is the one switch. viOS keeps no separate in-app pause, so the app and the phone can never disagree. (my call)
- If access was on and is now off (the user switched it off in Android, or Android reset it after an update), the screen goes back to the Off state, and the next Finance open shows one snackbar: "Wallet payments are off. Turn on". (my call)

### When entries are added
- Sync runs on Finance open and on resume, as it does now. When it adds entries, one snackbar: "Added 2 from Google Wallet" or "Added 2 wallet payments" (mixed wallets), with a **Show** action. Show turns on a "From wallet" filter on the home list, next to the existing category and group filter. (my call; see open question 1)
- No undo-all on the snackbar. Single entries delete the way they do today (swipe, with its own undo). (my call)

### Telling them apart
- Home list row: auto-added entries carry a small wallet mark (icon, no colour, in the meta line next to the category name). The rest of the row is unchanged: place as the title, category underneath, amount on the right. (my call; the designer draws the mark)
- Entry screen: a read-only line under the fields, "Added from Google Wallet". Every field stays editable as it is today. Editing doesn't remove the mark. (my call)

### Wrong or guessed category
- Learning is already built: the next payment at a place goes where the user last filed it. Re-filing one entry through the entry screen is all the "training" there is. (my call)
- When the category was a fallback guess (unknown place, or no place in the notification), the entry needs to look different so the user can find it and re-file it. See open question 3 for how. If no place was read, the row title falls back to the category name as it does today, and the entry screen shows "Place not in the notification". (my call)

### Amount differs from the receipt
Restaurant tips and fuel pre-authorisations can show a different amount from what's finally charged. The user fixes the amount on the entry screen. The wallet mark stays. viOS doesn't try to match a later correction notification. (my call)

### Also logged by hand
If the user also types the same purchase in by habit, there will be two entries. No automatic merge in v1. The wallet mark makes the pair easy to spot, and the user deletes one. (my call; see open question 5)

### Errors
- The inbox can't be read (a non-Android build or a platform error): the screen shows "Wallet payments aren't available on this phone." (my call)
- A sync that fails stays silent. The status line on the Wallet payments screen says what's waiting. (my call)

## Out of scope
- Bank SMS or other bank apps, and any wallet besides Google and Samsung.
- Income, refunds and P2P transfers. The parser skips them on purpose.
- Rules or templates for reading other notification formats.
- Currencies other than `$`.
- A review inbox of drafts that must be confirmed. This is only for if the owner picks it in open question 1.
- Anything shared between users.

## Open questions
1. **Decided (Dec 16): added straight away.** ~~Added straight away, or drafts to confirm?~~ The owner said "without me having to do anything". (a) Added straight away, with a snackbar and a "From wallet" filter (my pick). (b) Drafts in a "To check" list the user confirms, like Bluecoins: safer, but it's the manual step they want gone. (c) Added straight away, with only guessed-category entries held as drafts.
2. **Decided (Dec 16): a Finance settings screen behind a top-bar icon.** ~~Where does the setting live?~~ (a) A Finance settings screen behind an icon in the Finance top bar. It's the first one, and other Finance settings would go there later (my pick). (b) A row at the bottom of the Budget tab. (c) A one-time card on Finance home the first time, then (a) or (b). Principle 3 argues against (c).
3. **Decided (Dec 16): "Guessed · Misc" on the row, with a `category_guessed` column.** ~~How should a guessed category look?~~ (a) The row's meta line reads "Guessed · Misc" until the user opens and saves the entry or re-files it. Needs a `category_guessed` boolean on transactions (my pick). (b) No difference: it's just in Misc, and the "From wallet" filter finds it. (c) A count on the snackbar: "Added 3 · 1 needs a category".
4. **Decided (Dec 16, revised): (c) truly instant, no nudge notification.** When the listener keeps a purchase it starts a headless Flutter engine that runs the existing WalletImporter against Supabase with the saved session, so the entry exists within seconds while viOS is closed. If that fails (offline, signed out), the purchase waits and is logged on the next open, as today. ~~Does instant logging matter?~~ Today entries appear the next time viOS opens. (a) Fine as is, since the user sees them as soon as they look (my pick). (b) Post viOS's own quiet notification, "2 payments ready to add", so opening it logs them. (c) Truly instant: the listener writes to Supabase in the background. That needs a stored refresh token, retries and more battery work.
5. **Decided (lead's call): no, delete by hand.** ~~Catch double entries?~~ When the user types an entry with the same amount on the same day as a wallet entry. (a) No, delete by hand (my pick). (b) A gentle "Looks like a wallet entry already has this" on save. (c) Auto-merge.
6. **Decided (lead's call): drop waiting payments older than 60 days.** ~~How far back may it add?~~ Waiting payments older than (a) 60 days are dropped (my pick), (b) older than this month are dropped, or (c) all are kept.
7. **Decided (lead's call): available to everyone, off by default.** ~~Siblings: same feature for everyone, off by default?~~ Each person turns it on on their own phone (my pick). Or should it be hidden for users whose wallet shows a currency viOS can't read yet?

## Implementation plan

### Part 1: data layer and instant logging (backend-engineer; no UI, doesn't wait for the mock pick)
Existing files to read first: `android/app/src/main/kotlin/com/vinhbui/vios/{WalletNotificationListener,MainActivity}.kt`, `lib/features/finance/domain/{wallet_payment,wallet_import,finance_month,finance_repository}.dart`, `lib/features/finance/data/{wallet_sync,supabase_finance_repository}.dart`, `lib/main.dart`, `lib/core/env.dart`, `dev/finance_fixtures.dart`, `test/features/finance/{wallet_payment,wallet_import,supabase_finance_repository}_test.dart`.

1. **Migration** `supabase/migrations/<ts>_transactions_category_guessed.sql`: `alter table public.transactions add column category_guessed boolean not null default false;`. Don't edit the earlier wallet_key migration.
2. **Model**: `Transaction` gains `final Wallet? wallet` (from the `wallet_key` prefix `google:` / `samsung:`, via a `Wallet.fromKey` helper in wallet_payment.dart) and `final bool categoryGuessed` (default false). Keep both through `copyWith`. `loadMonth` selects `wallet_key, category_guessed`. `restoreTransaction` writes both back (wallet_key and category_guessed) so Undo keeps the mark. `updateTransaction` (`_row`) sets `category_guessed: false`: saving or re-filing the entry clears the guess. Update `FixtureFinanceRepository` to keep the fields.
3. **Importer**: `WalletPaymentRepository.add(payment, categoryId:, guessed:)`; stop writing a note (leave `note` default ''). `guessed` is true when the category came from the fallback, not `categoryAt`. Drop (remove from the inbox, don't log) payments whose date is more than 60 days before today (inject `today` into `WalletImporter`). `run()` returns a result with `added` and a per-wallet count, for the snackbar later.
4. **Sign-in guard**: the channel gains `setSignedIn(bool)`. Native stores it in the inbox prefs; while false, `onNotificationPosted` keeps nothing, and `setSignedIn(false)` empties the inbox. Dart calls it from `main.dart` on startup and on every Supabase `onAuthStateChange` (signed in = session != null).
5. **Instant logging**: after `WalletInbox.add`, the listener starts a headless run:
   - Dart: new `lib/wallet_background.dart` with `@pragma('vm:entry-point') Future<void> walletBackgroundMain()`. It calls `WidgetsFlutterBinding.ensureInitialized()`, `Supabase.initialize` with `Env` (the persisted session is read from storage as in the app), builds `WalletImporter` with `ChannelWalletInbox`, `SupabaseWalletPaymentRepository` and `SupabaseFinanceRepository` directly (no ProviderScope), runs it, then calls channel method `done`. Return early if `Env.isConfigured` is false or there's no session.
   - Kotlin: new `WalletBackgroundRunner` object. On the main looper, if no engine is running: `FlutterInjector.instance().flutterLoader()` start/ensure initialization, create `FlutterEngine(context.applicationContext)`, register the same `vios/wallet` handler on it (move the handler into a shared function used by MainActivity too), execute `DartEntrypoint(appBundlePath, "walletBackgroundMain")`. Destroy the engine on `done` or after 60 s. If a run is already going, mark "run again" so a payment that arrives mid-run isn't missed.
   - If MainActivity's engine is alive, also invoke `inboxChanged` on its channel; `WalletSync` listens for it and refreshes the Finance providers (it already syncs on resume; dedupe via `wallet_key` makes concurrent runs safe).
   - Network failure in the background leaves the payment in the inbox; the next app open logs it, as today.
6. **Tests**: update/add unit tests for the 60-day drop, `guessed`, no note, `Wallet.fromKey`, and `loadMonth` reading the two new columns (in supabase_finance_repository_test.dart's style). Run only those tests plus `flutter analyze`; restore `pubspec.lock` from git if `flutter` rewrote it. Flutter is at /home/claude/flutter-sdk/bin. You can't build the APK here (no Android SDK), so check the Kotlin by careful reading and say so.

### Part 2: screens (flutter-engineer). The owner picked option A.
Design source: canvas row "Wallet payments auto-add · Approved" (`project/WalletAddA.dc.html` on the mockups canvas). The values below are copied from it, so you don't need the canvas. All are DESIGN.md tokens, with no new colours or type. Read DESIGN.md, then `finance_home_screen.dart` (`_TopBar`, `_ToolPill`, `_TransactionRow`, `_AddButton`, the existing snackbars), `entry_screen.dart`, `finance_providers.dart` (`HomeFilter`), `app_router.dart` (`Routes`, finance routes) and `data/wallet_sync.dart` before editing.

1. **Status data** (`data/wallet_sync.dart` + domain): add a `WalletStatus` stored in SharedPreferences: `lastAddedAt`, today's count (date + count), and `waiting` with a reason (`none`, `noBudget`, `offline`). `WalletImporter.run` already returns a result. Extend it with how many it left waiting and why. Both `WalletSync` and `walletBackgroundMain` save it. Expose a `walletStatusProvider` and a `walletAccessProvider` (`hasAccess`; a `PlatformException` or `MissingPluginException` means "not available"). Refresh both on resume.
2. **Snackbar after a sync**: `WalletSync` publishes the last result through a small Notifier. Home listens and shows "Added 2 from Google Wallet", or "Added 2 wallet payments" when the wallets are mixed, with the action **Show**. Show sets a new `WalletFilter` (a `HomeFilter` subclass) on `homeFilterProvider`. If access was on and is now off, show one snackbar per app run: "Wallet payments are off." with the action **Turn on**, which calls `openAccessSettings`. While a snackbar is up, the FAB moves up out of its way. Use the Scaffold's own snackbar and FAB handling if it already does this.
3. **"From wallet" filter**: when `WalletFilter` is active, the list shows only entries with `wallet != null`. The filter pill is 150×48, `night-card` fill, label-large weight 600 "From wallet", and a 16px ✕ that clears it. Reuse `_ToolPill` if it fits. The list starts 8px lower while the pill shows.
4. **Top bar settings icon**: right of the month pill, which keeps its place. A 36px `night-card` disc holds a 20px `Icons.settings_outlined` in ink, with a 48px tap target and the tooltip "Settings". It pushes the new route `Routes.financeSettings = '/finance/settings'`, using the same night theme and page transition as the entry screen.
5. **Settings screen** (`presentation/finance_settings_screen.dart`, on a night screen with no cobalt):
   - Title "Settings" in headline-large (Playfair, as other titles).
   - The Wallet payments row is a `night-card` with 14px corners, 72px tall and 16px padding. It shows "Wallet payments" in title-medium, and under it "On" or "Off" in body-small, muted ink. On the right is a 52×32 switch. Off is a `night-rule` track with a 16px muted thumb. On is a teal track with a 24px `night-ground` thumb. The whole row is the tap target and calls `openAccessSettings` both ways. The switch only reflects `hasAccess`.
   - **Off**: a "PRIVACY" label in label-medium, 1.4 tracking. Under it, three hairline rows, each with a 20px soft-ink icon, a label-large title and a body-small soft-ink line:
     - **Reads**: "Only Google Wallet and Samsung Wallet payment notifications."
     - **Ignores**: "Every other notification. viOS drops it without reading or keeping it."
     - **Sends**: "The amount, place and day become an entry in your Finance. Nothing else leaves the phone."
     - Then one body-small soft line: "Android will say viOS can read all notifications. viOS ignores everything but your wallet."
   - **On**: the same privacy rows, without the Android line. A `night-card` status card holds one body-medium status line, a hairline, then "Wallets counted · Google Wallet, Samsung Wallet", which wraps at large text. The status lines are:
     - "Nothing yet. Your next wallet payment shows up here."
     - "Added 3 payments today · last at 2:14 PM" (use the device's local time format)
     - "2 payments waiting: set up December's budget to add them.", followed by a 48px row "Set up budget ›" (label-large ink, soft chevron) that goes to Budget
     - "2 payments waiting: they'll be added when you're back online."
   - **Not available**: no switch, "Not available" in muted ink, and an error row with a 20px seal-colour icon and body-medium seal text: "Wallet payments aren't available on this phone."
   - Re-check access on resume, so coming back from Android's page shows the new state.
6. **Home row mark** (`_TransactionRow`): when `transaction.wallet != null`, put a 13px wallet icon (`Icons.account_balance_wallet_outlined`) in soft ink at the start of the body-small meta line. Its semantics label is "From Google Wallet" or "From Samsung Wallet". When `categoryGuessed`, the meta line reads "Guessed" (ink, weight 500) then " · Misc" (the category name, in the meta's normal style).
7. **Entry screen**: for a wallet entry, add a read-only line above "Changes save as you make them". It is body-small soft ink, with a 13px wallet icon and the text "Added from Google Wallet" (or Samsung). Saving already clears `categoryGuessed` in the repository.
8. **App Map and tests**: add the settings screen (Off and On states) and the home row with the wallet mark to `dev/screens_test.dart`, with fixture wallet entries in `dev/finance_fixtures.dart`: a long merchant name, a $2,318.75 amount, and one guessed. Add widget tests for:
   - the settings states
   - the Show snackbar setting the filter
   - the filter's results
   - the row semantics label
   Use fakes for the channel and status. Tests must never hit the real MethodChannel.
