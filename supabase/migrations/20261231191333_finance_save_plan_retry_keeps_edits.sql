-- A new category's name or icon changed between a slow save and its retry is
-- saved too.

create or replace function public.save_plan(p_month date, p_items jsonb, p_today date)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  item jsonb;
  cat uuid;
  is_past boolean;
  in_plan boolean;
begin
  if jsonb_typeof(p_items) <> 'array' then
    raise exception 'p_items must be an array';
  end if;
  if p_today is null then
    raise exception 'p_today is required';
  end if;
  -- One save at a time per person, so a retry sees what the first try made.
  perform pg_advisory_xact_lock(
    hashtextextended('save_plan:' || (select auth.uid()), 0));
  is_past := p_month < date_trunc('month', p_today)::date;

  for item in select * from jsonb_array_elements(p_items) loop
    cat := (item ->> 'id')::uuid;

    if cat is null then
      -- A category of that name is one coming back to the plan, or the one an
      -- earlier try at this save made. Those also in p_items are being edited
      -- under their own id, so they aren't it.
      select c.id into cat
      from public.categories c
      where c."group" = (item ->> 'group')::public.budget_group
        and lower(btrim(c.name)) = lower(btrim(item ->> 'name'))
        and not exists (
          select 1 from jsonb_array_elements(p_items) other
          where (other ->> 'id')::uuid = c.id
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
        select not b.removed into in_plan
        from public.category_budgets b
        where b.category_id = cat and b.effective_month <= p_month
        order by b.effective_month desc
        limit 1;

        -- Already in the plan means an earlier try made it, so the latest name
        -- and icon win. One coming back keeps its own: past months show them.
        update public.categories
        set sort_order = (item ->> 'sort_order')::integer,
            name = case when in_plan then item ->> 'name' else name end,
            icon = case when in_plan then item ->> 'icon' else icon end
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
      if is_past then
        -- Keep the next month as it was, unless it already has its own row.
        insert into public.category_budgets
          (category_id, effective_month, amount_cents, due_day, removed)
        select
          cat,
          (p_month + interval '1 month')::date,
          coalesce(prev.amount_cents, 0),
          prev.due_day,
          coalesce(prev.removed, true)
        from (select 1) one
        left join lateral (
          select b.amount_cents, b.due_day, b.removed
          from public.category_budgets b
          where b.category_id = cat and b.effective_month <= p_month
          order by b.effective_month desc
          limit 1
        ) prev on true
        on conflict (category_id, effective_month) do nothing;
      end if;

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
