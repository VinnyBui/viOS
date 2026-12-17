# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users
The owner and developer (Vinh) first, then a few family members (siblings). Each has their own account and private data; the owner creates the accounts. Everyone uses it on their own Android phone, both for fast entry during the day (a few seconds to log something) and for deeper review sessions (totals, trends, progress).

## Product Purpose
viOS is a personal "operating system" in the loose sense: the one hub for day-to-day life. Now: Finance (with Split for bill math) and Fitness. Later: email, contacts, and a vault for passwords and important info. Success: it is the one place each user reaches for to log and understand their own money and training, fast enough to log in seconds and clear enough to review without exporting anything.

## Positioning
Built for the owner and a few family members, not the public. No public sign-up, marketing or social features. Onboarding stays minimal, only what a new family member needs. Screens must not hard-code the owner's own data or defaults; preferences are per user.

## Operating Context
- Sideloaded release APK, shared directly with family; not on the Play Store.
- Email + password sign-in via Supabase Auth; sign-ups disabled. The owner creates each account in the Supabase dashboard.
- Settings holds each user's profile (nickname), which module opens first, the wallet payments switch, the app version and a link to the latest release. Nickname and first module belong to the account, so they follow the user to a new phone.
- Two usage modes of equal weight: quick logging on the go, and sit-down review.

## Capabilities and Constraints
- Flutter + Supabase (Postgres + Auth), Riverpod, go_router.
- Only the Supabase publishable key ships in the app.
- Schema changes live in `supabase/migrations/` as SQL.
- Every table has row-level security scoped to the signed-in user.
- Money is US dollars only for now. Wallet payments shown in another currency are skipped, not logged; per-user currency is future work.

## Brand Commitments
- Name: viOS.
- Base: black "night" screens with paper-white text. There is no single app colour; each module has its own: Finance is cobalt #00216A, Fitness is red #D0453A. Login and the app icon are black. The full palette lives in `DESIGN.md`.

## Evidence on Hand
No real data yet. Do not invent balances, transactions or workout history in production screens.

## Product Principles
1. Logging is a few seconds or it won't happen: entry flows are short and thumb-reachable.
2. Review should explain itself: numbers come with the context needed to read them.
3. Few people, no ceremony: skip confirmations, onboarding and explanations a familiar user doesn't need.
4. Modules share one system, so gym and running feel like the same app as finance.
