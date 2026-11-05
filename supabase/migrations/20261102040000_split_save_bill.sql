-- Saves a bill and its shares in one step, so an edit can never leave a bill
-- with half its shares. With p_id null it adds a bill; with an id it replaces
-- that bill, or puts a deleted one back for Undo. A settled group is
-- read-only. Runs as the caller, so row-level security still applies.
create or replace function public.save_split_bill(
  p_id uuid,
  p_group uuid,
  p_paid_by uuid,
  p_place text,
  p_date date,
  p_draft jsonb,
  p_shares jsonb
) returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_id uuid := coalesce(p_id, gen_random_uuid());
begin
  if not exists (
    select 1 from public.split_groups
    where id = p_group and settled_at is null
  ) then
    raise exception 'split group is settled or missing';
  end if;

  insert into public.split_bills
    (id, group_id, paid_by, place, occurred_on, total_cents, draft)
  values (
    v_id, p_group, p_paid_by, coalesce(p_place, ''), p_date,
    (select coalesce(sum((e ->> 'cents')::bigint), 0)
       from jsonb_array_elements(p_shares) e),
    coalesce(p_draft, '{}'::jsonb)
  )
  on conflict (id) do update set
    paid_by = excluded.paid_by,
    place = excluded.place,
    occurred_on = excluded.occurred_on,
    total_cents = excluded.total_cents,
    draft = excluded.draft
  where public.split_bills.group_id = p_group;

  -- The id belongs to a bill in another group: leave its shares alone.
  if not found then
    raise exception 'split bill is in another group';
  end if;

  delete from public.split_bill_shares where bill_id = v_id;
  insert into public.split_bill_shares (bill_id, person_id, cents)
  select v_id, (e ->> 'person')::uuid, (e ->> 'cents')::bigint
  from jsonb_array_elements(p_shares) e;

  return v_id;
end;
$$;

revoke execute on function public.save_split_bill(
  uuid, uuid, uuid, text, date, jsonb, jsonb
) from public, anon;
grant execute on function public.save_split_bill(
  uuid, uuid, uuid, text, date, jsonb, jsonb
) to authenticated;
