-- archived_at was the first way to retire a category, before removal
-- became per month (category_budgets.removed). Nothing ever set it.
-- save_plan stops checking it first: plpgsql doesn't track the columns
-- it uses, so dropping it under the old function would only fail later.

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
      -- Out of the plan: removed as of p_month, or no budget by then.
      select c.id into cat
      from public.categories c
      where c."group" = (item ->> 'group')::public.budget_group
        and lower(btrim(c.name)) = lower(btrim(item ->> 'name'))
        and not exists (
          select 1 from (
            select b.removed from public.category_budgets b
            where b.category_id = c.id and b.effective_month <= p_month
            order by b.effective_month desc
            limit 1
          ) latest
          where not latest.removed
        )
      order by c.created_at desc
      limit 1;

      if cat is null then
        insert into public.categories ("group", name, icon, sort_order)
        values (
          (item ->> 'group')::public.budget_group,
          item ->> 'name',
          item ->> 'icon',
          (item ->> 'sort_order')::integer
        )
        returning id into cat;
      else
        update public.categories
        set sort_order = (item ->> 'sort_order')::integer
        where id = cat;
      end if;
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

alter table public.categories drop column archived_at;
