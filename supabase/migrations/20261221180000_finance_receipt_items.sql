-- Finance: the items behind an entry logged from a split, and the group bill
-- it came from.

-- Lets receipt_items prove an entry belongs to the same user.
alter table public.transactions
  add constraint transactions_id_user_id_key unique (id, user_id);

alter table public.transactions add column split_bill_id uuid;
-- Only the link is cleared when the bill goes; user_id stays.
alter table public.transactions
  add constraint transactions_split_bill_fkey
  foreign key (split_bill_id, user_id)
  references public.split_bills (id, user_id)
  on delete set null (split_bill_id);

create index transactions_split_bill_user_idx
  on public.transactions (split_bill_id, user_id);

create table public.receipt_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  transaction_id uuid not null,
  line_no integer not null check (line_no > 0),
  name text not null check (char_length(name) <= 200),
  -- The printed line, before tax, tip and bill discount.
  cents bigint not null check (cents >= 0),
  -- The user's part of the line; null for an even split.
  my_cents bigint check (my_cents >= 0),
  created_at timestamptz not null default now(),
  unique (transaction_id, line_no),
  foreign key (transaction_id, user_id)
    references public.transactions (id, user_id) on delete cascade
);

create index receipt_items_user_id_idx on public.receipt_items (user_id);
create index receipt_items_transaction_user_idx
  on public.receipt_items (transaction_id, user_id);

alter table public.receipt_items enable row level security;
revoke all on public.receipt_items from anon;
grant select, insert, update, delete on public.receipt_items to authenticated;

create policy "Own receipt items: all" on public.receipt_items
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Saves an entry with its items and bill link, all or nothing, and returns
-- its id. A new entry leaves p_id and the parameters after it at their
-- defaults; Undo of a delete passes them to put the entry back as it was.
-- A bill that's gone by now is left unlinked rather than failing the save.
-- Runs as the caller, so row-level security scopes every row to auth.uid().
create function public.save_entry(
  p_category_id uuid,
  p_amount_cents bigint,
  p_occurred_on date,
  p_note text default '',
  p_location text default null,
  p_items jsonb default '[]'::jsonb,
  p_split_bill_id uuid default null,
  p_every_month boolean default false,
  p_id uuid default null,
  p_created_at timestamptz default null,
  p_wallet_key text default null,
  p_category_guessed boolean default false,
  p_repeating_id uuid default null
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  entry_id uuid := coalesce(p_id, gen_random_uuid());
begin
  insert into public.transactions
    (id, category_id, amount_cents, occurred_on, note, location,
     split_bill_id, created_at, wallet_key, category_guessed, repeating_id)
  values (
    entry_id, p_category_id, p_amount_cents, p_occurred_on, p_note,
    p_location,
    (select b.id from public.split_bills b where b.id = p_split_bill_id),
    coalesce(p_created_at, now()), p_wallet_key, p_category_guessed,
    p_repeating_id
  );

  insert into public.receipt_items
    (transaction_id, line_no, name, cents, my_cents)
  select
    entry_id,
    e.line_no,
    e.item ->> 'name',
    (e.item ->> 'cents')::bigint,
    (e.item ->> 'my_cents')::bigint
  from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
    with ordinality as e (item, line_no);

  if p_every_month then
    perform public.start_repeating(entry_id);
  end if;

  return entry_id;
end;
$$;

revoke all on function public.save_entry(
  uuid, bigint, date, text, text, jsonb, uuid, boolean, uuid, timestamptz,
  text, boolean, uuid
) from public, anon;
grant execute on function public.save_entry(
  uuid, bigint, date, text, text, jsonb, uuid, boolean, uuid, timestamptz,
  text, boolean, uuid
) to authenticated;
