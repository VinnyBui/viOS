-- A removed category with nothing to keep is deleted for real: no entries
-- logged to it and no budget for any other month. Anything with history
-- is still only hidden from the month on, so older months stay intact.

create or replace function public.save_plan(p_month date, p_items jsonb)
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

    if coalesce((item ->> 'removed')::boolean, false)
       and not exists (
         select 1 from public.category_budgets
         where category_id = cat and effective_month <> p_month
       )
       and not exists (
         select 1 from public.transactions where category_id = cat
       ) then
      -- Its one budget row goes with it (on delete cascade).
      delete from public.categories where id = cat;
    end if;
  end loop;
end;
$$;

-- Categories already removed everywhere with nothing logged (OT, removed
-- before this rule existed).
delete from public.categories c
where exists (
    select 1 from public.category_budgets b where b.category_id = c.id
  )
  and not exists (
    select 1 from public.category_budgets b
    where b.category_id = c.id and not b.removed
  )
  and not exists (
    select 1 from public.transactions t where t.category_id = c.id
  );
