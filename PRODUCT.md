# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users
One person: the owner and developer (Vinh). Uses it on their own Android phone, both for fast entry during the day (a few seconds to log something) and for deeper review sessions (totals, trends, progress).

## Product Purpose
viOS is a personal life tracker. Finance comes first, then gym, running and other day-to-day modules. Success: it is the one place the owner reaches for to log and understand their own money and training, fast enough to log in seconds and clear enough to review without exporting anything.

## Positioning
Built for exactly one user, so it carries no onboarding, marketing, multi-user or social features. Every screen can assume the owner's own habits and vocabulary.

## Operating Context
- Sideloaded release APK on the owner's phone; not on the Play Store.
- Email + password sign-in via Supabase Auth; sign-ups disabled.
- Two usage modes of equal weight: quick logging on the go, and sit-down review.

## Capabilities and Constraints
- Flutter + Supabase (Postgres + Auth), Riverpod, go_router.
- Only the Supabase publishable key ships in the app.
- Schema changes live in `supabase/migrations/` as SQL.
- Undecided: what the finance tracker measures (to be asked before designing tables).

## Brand Commitments
- Name: viOS.
- Main color: #231942 (deep indigo). The owner asked for it as the primary color, or as the base of the dark theme.

## Evidence on Hand
No real data yet. Do not invent balances, transactions or workout history in production screens.

## Product Principles
1. Logging is a few seconds or it won't happen: entry flows are short and thumb-reachable.
2. Review should explain itself: numbers come with the context needed to read them.
3. One person, no ceremony: skip confirmations, onboarding and explanations the owner doesn't need.
4. Modules share one system, so gym and running feel like the same app as finance.
