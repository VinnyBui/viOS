-- Finance: the monthly plan (categories and their budgets) and what's logged
-- against it. One user, but every row is still scoped to auth.uid().

create type public.budget_group as enum (
  'income', 'savings', 'bills', 'expenses', 'debt'
);

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  "group" public.budget_group not null,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  icon text not null default 'misc',
  sort_order integer not null default 0,
  -- Archived categories keep their history but leave the plan.
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  -- Lets the tables below prove a category belongs to the same user.
  unique (id, user_id)
);

create index categories_user_id_idx on public.categories (user_id);

-- A month's budget for a category is the row with the latest
-- effective_month on or before that month, so a change applies to that
-- month and every month after, and earlier months keep what they had.
create table public.category_budgets (
  category_id uuid not null,
  user_id uuid not null default auth.uid(),
  effective_month date not null
    check (extract(day from effective_month) = 1),
  amount_cents bigint not null check (amount_cents >= 0),
  due_day smallint check (due_day between 1 and 31),
  created_at timestamptz not null default now(),
  primary key (category_id, effective_month),
  foreign key (category_id, user_id)
    references public.categories (id, user_id) on delete cascade
);

create index category_budgets_user_month_idx
  on public.category_budgets (user_id, effective_month);
create index category_budgets_category_user_idx
  on public.category_budgets (category_id, user_id);

create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid(),
  category_id uuid not null,
  -- Always positive; the category's group says whether it came in or went out.
  amount_cents bigint not null check (amount_cents > 0),
  occurred_on date not null,
  note text not null default '' check (char_length(note) <= 200),
  created_at timestamptz not null default now(),
  foreign key (category_id, user_id)
    references public.categories (id, user_id) on delete restrict
);

create index transactions_user_occurred_idx
  on public.transactions (user_id, occurred_on);
create index transactions_category_user_idx
  on public.transactions (category_id, user_id);

alter table public.categories enable row level security;
alter table public.category_budgets enable row level security;
alter table public.transactions enable row level security;

revoke all on public.categories, public.category_budgets, public.transactions
  from anon;
grant select, insert, update, delete
  on public.categories, public.category_budgets, public.transactions
  to authenticated;

create policy "Own categories: select" on public.categories
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Own categories: insert" on public.categories
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Own categories: update" on public.categories
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "Own categories: delete" on public.categories
  for delete to authenticated using ((select auth.uid()) = user_id);

create policy "Own budgets: select" on public.category_budgets
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Own budgets: insert" on public.category_budgets
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Own budgets: update" on public.category_budgets
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "Own budgets: delete" on public.category_budgets
  for delete to authenticated using ((select auth.uid()) = user_id);

create policy "Own transactions: select" on public.transactions
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Own transactions: insert" on public.transactions
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Own transactions: update" on public.transactions
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "Own transactions: delete" on public.transactions
  for delete to authenticated using ((select auth.uid()) = user_id);
