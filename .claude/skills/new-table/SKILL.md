---
name: new-table
description: Use when adding a new Supabase table (or set of tables) to viOS — the migration with user_id and RLS, the domain repository interface, the Supabase implementation and provider, and the in-memory test fake.
---

# New table in viOS

Every table is per-user. Copy the patterns below; `supabase/migrations/20261102033403_split_groups.sql` is the reference.

## 1. Migration
`supabase migration new <module>_<what>` → edit the file in `supabase/migrations/`. Start with a one-line comment on what it's for.

```sql
create table public.<module>_<things> (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  created_at timestamptz not null default now(),
  unique (id, user_id)
);
create index <module>_<things>_user_id_idx on public.<module>_<things> (user_id);

-- Child tables carry user_id too and reference the parent by (id, user_id),
-- so a row can never point at another user's parent:
--   foreign key (parent_id, user_id) references public.<parent> (id, user_id) on delete cascade

alter table public.<module>_<things> enable row level security;
revoke all on public.<module>_<things> from anon;
grant select, insert, update, delete on public.<module>_<things> to authenticated;

create policy "Own <things>: all" on public.<module>_<things>
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
```

Rules:
- Money is `bigint` cents. Text has a length `check`. Optional text is `null`, not `''`.
- Index every foreign key and every `user_id` lookup.
- RPCs: `security invoker` unless there's a written reason; never take a user id as a parameter, use `auth.uid()`.
- Shared between users (e.g. a group several people see)? Stop. That needs an owner-approved design in the spec with explicit RLS for who sees what.
- No seed rows with real or owner data.

## 2. Domain (`lib/features/<module>/domain/`)
- Models: immutable, amounts as `int` cents.
- `abstract interface class <Module>Repository` with async methods. Failures throw a domain failure type (e.g. `FitnessFailure(message)`) whose message is user-facing: what happened and what to do, never raw server text.

## 3. Data (`lib/features/<module>/data/`)
- `supabase_<module>_repository.dart` implements the interface with `SupabaseClient`. Catch `PostgrestException` and rethrow as the domain failure.
- The provider sits next to it in `<module>_providers.dart`:
  ```dart
  final <module>RepositoryProvider = Provider<<Module>Repository>(
    (ref) => Supabase<Module>Repository(ref.watch(supabaseClientProvider)),
  );
  ```

## 4. Fake (`test/fake_<module>.dart`)
In-memory, "the way the tables would". Include `String? failWith` that makes every call throw the domain failure (like being offline), plus counters (`saves`) tests can assert on. See `test/fake_fitness.dart`.

## 5. Check
`dart format`, `flutter analyze` and `flutter test` on what you touched (the full suite runs in QA). Then Supabase `get_advisors` (security + performance). Don't apply the migration; report its file name.
