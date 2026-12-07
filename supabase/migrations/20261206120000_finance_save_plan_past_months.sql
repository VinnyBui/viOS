-- Editing a month that has already started changes that month only.
--
-- A month's budget is still the latest row on or before it, so a new month
-- starts from the one before it. But once a month has started it is a
-- snapshot: when the plan is saved for a past month, the next month is
-- pinned with what it was inheriting, so the edit stops there.
-- A category that didn't exist yet is pinned as removed. The current month
-- still carries forward into months that haven't started.
--
-- p_today is the app's today, so "has started" doesn't depend on the
-- server's clock or time zone.

drop function public.save_plan(date, jsonb);

create function public.save_plan(p_month date, p_items jsonb, p_today date)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  item jsonb;
  cat uuid;
  is_past boolean;
begin
  if jsonb_typeof(p_items) <> 'array' then
    raise exception 'p_items must be an array';
  end if;
  if p_today is null then
    raise exception 'p_today is required';
  end if;
  is_past := p_month < date_trunc('month', p_today)::date;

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

revoke all on function public.save_plan(date, jsonb, date) from public, anon;
grant execute on function public.save_plan(date, jsonb, date) to authenticated;
