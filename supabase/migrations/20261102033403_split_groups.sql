-- Split groups: bills added over time and combined into who pays whom.
-- One user, but every row is still scoped to auth.uid().

create table public.split_groups (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  -- Set while settled, which makes the group read-only; reopening clears it.
  settled_at timestamptz,
  created_at timestamptz not null default now(),
  unique (id, user_id)
);

create index split_groups_user_id_idx on public.split_groups (user_id);

create table public.split_people (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid(),
  group_id uuid not null,
  -- The owner has is_me set and no name of their own.
  is_me boolean not null default false,
  name text not null default '' check (char_length(name) <= 60),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  unique (id, user_id),
  foreign key (group_id, user_id)
    references public.split_groups (id, user_id) on delete cascade
);

create index split_people_group_user_idx
  on public.split_people (group_id, user_id);
create unique index split_people_one_me_idx
  on public.split_people (group_id) where is_me;

create table public.split_bills (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid(),
  group_id uuid not null,
  paid_by uuid not null,
  place text not null default '' check (char_length(place) <= 100),
  occurred_on date not null,
  total_cents bigint not null check (total_cents >= 0),
  -- The whole split as it was typed, so Edit bill can reopen its steps.
  draft jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (id, user_id),
  foreign key (group_id, user_id)
    references public.split_groups (id, user_id) on delete cascade,
  foreign key (paid_by, user_id)
    references public.split_people (id, user_id) on delete restrict
);

create index split_bills_group_user_idx
  on public.split_bills (group_id, user_id);
create index split_bills_paid_by_user_idx
  on public.split_bills (paid_by, user_id);

create table public.split_bill_shares (
  bill_id uuid not null,
  person_id uuid not null,
  user_id uuid not null default auth.uid(),
  cents bigint not null check (cents >= 0),
  primary key (bill_id, person_id),
  foreign key (bill_id, user_id)
    references public.split_bills (id, user_id) on delete cascade,
  foreign key (person_id, user_id)
    references public.split_people (id, user_id) on delete restrict
);

create index split_bill_shares_bill_user_idx
  on public.split_bill_shares (bill_id, user_id);
create index split_bill_shares_person_user_idx
  on public.split_bill_shares (person_id, user_id);

alter table public.split_groups enable row level security;
alter table public.split_people enable row level security;
alter table public.split_bills enable row level security;
alter table public.split_bill_shares enable row level security;

revoke all on public.split_groups, public.split_people, public.split_bills,
  public.split_bill_shares from anon;
grant select, insert, update, delete on public.split_groups,
  public.split_people, public.split_bills, public.split_bill_shares
  to authenticated;

create policy "Own split groups: all" on public.split_groups
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "Own split people: all" on public.split_people
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "Own split bills: all" on public.split_bills
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "Own split bill shares: all" on public.split_bill_shares
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
