-- Budget setup: the plan is edited in the app, a month at a time.

-- A category leaves the plan from a month on with a budget row marked
-- removed, so earlier months keep it (and the entries logged to it).
alter table public.category_budgets
  add column removed boolean not null default false;

-- Saves the plan's changes from p_month on, all or nothing. Each item is
-- one category:
--   id            null for a new category
--   group, name, icon, sort_order
--   details       true when name, icon or order changed
--   budget        true when the amount, due day or removed changed
--   amount_cents, due_day, removed
-- Runs as the caller, so row-level security still scopes every row to
-- auth.uid(); a category id that isn't the caller's matches nothing.
create function public.save_plan(p_month date, p_items jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  item jsonb;
  cat uuid;
begin
  if jsonb_typeof(p_items) <> 'array' then
    raise exception 'p_items must be an array';
  end if;

  for item in select * from jsonb_array_elements(p_items) loop
    cat := (item ->> 'id')::uuid;

    if cat is null then
      insert into public.categories ("group", name, icon, sort_order)
      values (
        (item ->> 'group')::public.budget_group,
        item ->> 'name',
        item ->> 'icon',
        (item ->> 'sort_order')::integer
      )
      returning id into cat;
    elsif (item ->> 'details')::boolean then
      update public.categories
      set name = item ->> 'name',
          icon = item ->> 'icon',
          sort_order = (item ->> 'sort_order')::integer
      where id = cat;
      if not found then
        raise exception 'category % not found', cat;
      end if;
    end if;

    if (item ->> 'id') is null or (item ->> 'budget')::boolean then
      insert into public.category_budgets
        (category_id, effective_month, amount_cents, due_day, removed)
      values (
        cat,
        p_month,
        (item ->> 'amount_cents')::bigint,
        (item ->> 'due_day')::smallint,
        coalesce((item ->> 'removed')::boolean, false)
      )
      on conflict (category_id, effective_month) do update
      set amount_cents = excluded.amount_cents,
          due_day = excluded.due_day,
          removed = excluded.removed;
    end if;
  end loop;
end;
$$;

revoke all on function public.save_plan(date, jsonb) from public, anon;
grant execute on function public.save_plan(date, jsonb) to authenticated;
