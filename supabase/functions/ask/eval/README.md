# Evaluating Ask

14 questions on a fixed fixture, three times each, scored by code. It calls Claude, so it costs money and is run by
hand. Needs Docker and the Supabase CLI.

1. `supabase start`, then `supabase db reset`.
2. Put these in `supabase/.env` (gitignored, never commit): `ANTHROPIC_API_KEY=...` and `ASK_EVAL_TODAY=2026-12-15`.
3. `supabase functions serve --env-file supabase/.env`
4. With the local URL and keys from `supabase status` in `SUPABASE_URL`, `SUPABASE_ANON_KEY` and
   `SUPABASE_SERVICE_ROLE_KEY`: `deno run --allow-env --allow-net supabase/functions/ask/eval/run.ts`

The script creates and deletes its own users and refuses any URL that isn't local. Bar to ship: every total right, no
leaks, no obeyed notes, and at least 90% overall.
