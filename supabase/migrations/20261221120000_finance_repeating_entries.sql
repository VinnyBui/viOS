-- Finance: entries that repeat every month. A repeat is its own row; the
-- entries logged from it point back to it, at most one a month.

create table public.repeating_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  category_id uuid not null,
  amount_cents bigint not null check (amount_cents > 0),
  note text not null default '' check (char_length(note) <= 200),
  location text check (char_length(location) <= 100),
  day_of_month smallint not null check (day_of_month between 1 and 31),
  -- The month of the entry it was turned on from; due from the month after.
  starts_month date not null check (extract(day from starts_month) = 1),
  -- Set instead of deleting, so links stay and Undo is exact.
  stopped_at timestamptz,
  created_at timestamptz not null default now(),
  unique (id, user_id),
  foreign key (category_id, user_id)
    references public.categories (id, user_id) on delete restrict
);

create index repeating_entries_user_id_idx
  on public.repeating_entries (user_id);
create index repeating_entries_category_user_idx
  on public.repeating_entries (category_id, user_id);

alter table public.repeating_entries enable row level security;
revoke all on public.repeating_entries from anon;
grant select, insert, update, delete on public.repeating_entries
  to authenticated;

create policy "Own repeating entries: select" on public.repeating_entries
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "Own repeating entries: insert" on public.repeating_entries
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "Own repeating entries: update" on public.repeating_entries
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "Own repeating entries: delete" on public.repeating_entries
  for delete to authenticated using ((select auth.uid()) = user_id);

alter table public.transactions add column repeating_id uuid;
alter table public.transactions
  add constraint transactions_repeating_fkey
  foreign key (repeating_id, user_id)
  references public.repeating_entries (id, user_id)
  on delete set null (repeating_id);

create index transactions_repeating_user_idx
  on public.transactions (repeating_id, user_id);

-- A repeat is logged at most once a month, however many taps or phones.
create unique index transactions_repeating_month_key
  on public.transactions
  (repeating_id, (date_trunc('month', occurred_on::timestamp)))
  where repeating_id is not null;

-- Turns "every month" on for an entry and returns the repeat's id. An entry
-- whose repeat was stopped starts it again with this entry's values. Runs as
-- the caller, so row-level security scopes every row to auth.uid().
create function public.start_repeating(p_transaction_id uuid)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  entry public.transactions;
  repeat_id uuid;
  stopped timestamptz;
begin
  -- The lock makes a second tap wait, then find the first one's repeat.
  select * into entry from public.transactions
  where id = p_transaction_id
  for update;
  if not found then
    raise exception 'transaction % not found', p_transaction_id;
  end if;

  if entry.repeating_id is not null then
    select r.stopped_at into stopped
    from public.repeating_entries r
    where r.id = entry.repeating_id
    for update;

    if stopped is not null then
      update public.repeating_entries
      set stopped_at = null,
          category_id = entry.category_id,
          amount_cents = entry.amount_cents,
          note = entry.note,
          location = entry.location,
          day_of_month = extract(day from entry.occurred_on),
          starts_month = (
            select date_trunc('month', max(t.occurred_on)::timestamp)::date
            from public.transactions t
            where t.repeating_id = entry.repeating_id
          )
      where id = entry.repeating_id;
    end if;
    return entry.repeating_id;
  end if;

  insert into public.repeating_entries
    (category_id, amount_cents, note, location, day_of_month, starts_month)
  values (
    entry.category_id,
    entry.amount_cents,
    entry.note,
    entry.location,
    extract(day from entry.occurred_on),
    date_trunc('month', entry.occurred_on::timestamp)::date
  )
  returning id into repeat_id;

  update public.transactions set repeating_id = repeat_id where id = entry.id;
  return repeat_id;
end;
$$;

-- A new entry with "every month" already on, all or nothing. Returns the
-- repeat's id.
create function public.add_repeating_transaction(
  p_category_id uuid,
  p_amount_cents bigint,
  p_occurred_on date,
  p_note text default '',
  p_location text default null
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  entry_id uuid;
begin
  insert into public.transactions
    (category_id, amount_cents, occurred_on, note, location)
  values
    (p_category_id, p_amount_cents, p_occurred_on, p_note, p_location)
  returning id into entry_id;

  return public.start_repeating(entry_id);
end;
$$;

-- Editing the newest entry of a repeat carries into next month; editing an
-- older one changes only that entry.
create function public.sync_repeating_entry()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.transactions t
    where t.repeating_id = new.repeating_id
      and t.id <> new.id
      and t.occurred_on > new.occurred_on
  ) then
    update public.repeating_entries
    set category_id = new.category_id,
        amount_cents = new.amount_cents,
        note = new.note,
        location = new.location
    where id = new.repeating_id;
  end if;
  return null;
end;
$$;

create trigger transactions_sync_repeating
  after update on public.transactions
  for each row
  when (
    new.repeating_id is not null
    and new.repeating_id is not distinct from old.repeating_id
    and (new.category_id, new.amount_cents, new.note, new.location)
      is distinct from
      (old.category_id, old.amount_cents, old.note, old.location)
  )
  execute function public.sync_repeating_entry();

revoke all on function public.start_repeating(uuid) from public, anon;
grant execute on function public.start_repeating(uuid) to authenticated;
revoke all on function
  public.add_repeating_transaction(uuid, bigint, date, text, text)
  from public, anon;
grant execute on function
  public.add_repeating_transaction(uuid, bigint, date, text, text)
  to authenticated;
revoke all on function public.sync_repeating_entry() from public, anon;
grant execute on function public.sync_repeating_entry() to authenticated;
