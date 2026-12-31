-- A new category carries an id made on the phone (new_id), so a retry finds the
-- one an earlier try made, even under another name or icon. App versions that
-- send no new_id are matched by name.

create or replace function public.save_plan(p_month date, p_items jsonb, p_today date)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  item jsonb;
  cat uuid;
  v_new_id uuid;
  is_past boolean;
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
      v_new_id := (item ->> 'new_id')::uuid;

      update public.categories
      set name = item ->> 'name',
          icon = item ->> 'icon',
          sort_order = (item ->> 'sort_order')::integer
      where id = v_new_id
      returning id into cat;

      if cat is null then
        -- One of that name comes back to the plan as it was, since past months
        -- show it too. Those p_items names by id are other categories.
        update public.categories
        set sort_order = (item ->> 'sort_order')::integer
        where id = (
          select c.id
          from public.categories c
          where c."group" = (item ->> 'group')::public.budget_group
            and lower(btrim(c.name)) = lower(btrim(item ->> 'name'))
            and not exists (
              select 1 from jsonb_array_elements(p_items) other
              where c.id in (
                (other ->> 'id')::uuid, (other ->> 'new_id')::uuid
              )
            )
          order by c.created_at desc
          limit 1
        )
        returning id into cat;
      end if;

      if cat is null then
        insert into public.categories (id, "group", name, icon, sort_order)
        values (
          coalesce(v_new_id, gen_random_uuid()),
          (item ->> 'group')::public.budget_group,
          item ->> 'name',
          item ->> 'icon',
          (item ->> 'sort_order')::integer
        )
        returning id into cat;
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
