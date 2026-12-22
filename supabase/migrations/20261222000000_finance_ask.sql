-- Finance: Ask. Who can use it, what each question used, the search vectors,
-- and the read-only queries the model calls as tools.

create extension if not exists vector with schema extensions;

-- Who can use Ask. No row means no Ask. The owner adds rows in the Supabase
-- dashboard; nobody can write them through the API.
create table public.ask_access (
  user_id uuid primary key references auth.users (id) on delete cascade,
  enabled boolean not null default false,
  daily_limit integer not null default 50 check (daily_limit >= 0),
  monthly_limit integer not null default 500 check (monthly_limit >= 0),
  created_at timestamptz not null default now()
);

alter table public.ask_access enable row level security;
revoke all on public.ask_access from anon, authenticated;
grant select on public.ask_access to authenticated;

create policy "Own ask access: select" on public.ask_access
  for select to authenticated using ((select auth.uid()) = user_id);

-- One row per question, never the question or the answer. Written only by
-- ask_begin and ask_finish.
create table public.ask_usage (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  status text not null default 'started'
    check (status in ('started', 'answered', 'unverified', 'failed')),
  model text check (char_length(model) <= 60),
  model_calls integer not null default 0 check (model_calls >= 0),
  input_tokens integer not null default 0 check (input_tokens >= 0),
  output_tokens integer not null default 0 check (output_tokens >= 0)
);

create index ask_usage_user_created_idx
  on public.ask_usage (user_id, created_at);

alter table public.ask_usage enable row level security;
revoke all on public.ask_usage from anon, authenticated;
grant select on public.ask_usage to authenticated;

create policy "Own ask usage: select" on public.ask_usage
  for select to authenticated using ((select auth.uid()) = user_id);

-- Checks access and both limits and records the question, in one step.
-- Security definer because the caller can't write ask_usage. Takes no user
-- id. The lock on the access row makes parallel calls queue, so each counts
-- the ones before it. Days and months are UTC.
-- Returns {"id": …} or {"error": "access_off"|"daily_limit"|"monthly_limit"}.
create function public.ask_begin()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  access public.ask_access;
  used integer;
  new_id uuid;
begin
  select * into access from public.ask_access
  where user_id = uid
  for update;
  if not found or not access.enabled then
    return jsonb_build_object('error', 'access_off');
  end if;

  select count(*) into used from public.ask_usage
  where user_id = uid
    and created_at >= date_trunc('month', now(), 'UTC');
  if used >= access.monthly_limit then
    return jsonb_build_object('error', 'monthly_limit');
  end if;

  select count(*) into used from public.ask_usage
  where user_id = uid
    and created_at >= date_trunc('day', now(), 'UTC');
  if used >= access.daily_limit then
    return jsonb_build_object('error', 'daily_limit');
  end if;

  insert into public.ask_usage (user_id) values (uid) returning id into new_id;
  return jsonb_build_object('id', new_id);
end;
$$;

-- Records how a question went, once. It can't add, remove or move a row, so
-- it can't change what counts towards a limit.
create function public.ask_finish(
  p_id uuid,
  p_status text,
  p_model text,
  p_model_calls integer,
  p_input_tokens integer,
  p_output_tokens integer
)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.ask_usage
  set status = p_status,
      model = p_model,
      model_calls = p_model_calls,
      input_tokens = p_input_tokens,
      output_tokens = p_output_tokens
  where id = p_id
    and user_id = auth.uid()
    and status = 'started';
$$;

-- Lets search_embeddings prove an item belongs to the same user.
alter table public.receipt_items
  add constraint receipt_items_id_user_id_key unique (id, user_id);

-- A vector for one source: an entry, a receipt item, or a line of a group
-- bill (line 0 is its place). It counts only while text_hash matches the
-- live text.
create table public.search_embeddings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  transaction_id uuid,
  item_id uuid,
  bill_id uuid,
  line_no integer check (line_no >= 0),
  text_hash text not null check (char_length(text_hash) = 32),
  embedding extensions.vector(384) not null,
  created_at timestamptz not null default now(),
  check (num_nonnulls(transaction_id, item_id, bill_id) = 1),
  check ((bill_id is null) = (line_no is null)),
  unique (transaction_id),
  unique (item_id),
  unique (bill_id, line_no),
  foreign key (transaction_id, user_id)
    references public.transactions (id, user_id) on delete cascade,
  foreign key (item_id, user_id)
    references public.receipt_items (id, user_id) on delete cascade,
  foreign key (bill_id, user_id)
    references public.split_bills (id, user_id) on delete cascade
);

-- No vector index: search is exact over one user's rows.
create index search_embeddings_user_id_idx
  on public.search_embeddings (user_id);
create index search_embeddings_transaction_user_idx
  on public.search_embeddings (transaction_id, user_id);
create index search_embeddings_item_user_idx
  on public.search_embeddings (item_id, user_id);
create index search_embeddings_bill_user_idx
  on public.search_embeddings (bill_id, user_id);

alter table public.search_embeddings enable row level security;
revoke all on public.search_embeddings from anon;
grant select, insert, update, delete on public.search_embeddings
  to authenticated;

create policy "Own search embeddings: all" on public.search_embeddings
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Everything below runs as the caller, so row-level security scopes every
-- row to auth.uid().

-- What two spellings of a place share. Mirrors placeKey in analytics.dart.
create function public.ask_place_key(p_place text)
returns text
language sql
immutable
security invoker
set search_path = ''
as $$
  select coalesce(
    nullif(
      btrim(
        regexp_replace(
          regexp_replace(
            regexp_replace(
              regexp_replace(s, '[^[:alnum:]\u0300-\u036f]+$', ''),
              '(\s+#?|#)\s*[0-9]+$', ''
            ),
            '[^[:alnum:][:space:]\u0300-\u036f]', '', 'g'
          ),
          '\s+', ' ', 'g'
        )
      ),
      ''
    ),
    s
  )
  from (select lower(btrim(p_place, E' \t\r\n')) as s) as l;
$$;

create function public.ask_sources()
returns table (
  transaction_id uuid,
  item_id uuid,
  bill_id uuid,
  line_no integer,
  content text,
  text_hash text
)
language sql
stable
security invoker
set search_path = ''
as $$
  select s.transaction_id, s.item_id, s.bill_id, s.line_no, s.content,
         md5(s.content)
  from (
    select t.id as transaction_id, null::uuid as item_id,
           null::uuid as bill_id, null::integer as line_no,
           concat_ws(' · ', nullif(btrim(t.location), ''),
                     nullif(btrim(t.note), ''), c.name) as content
    from public.transactions t
    join public.categories c on c.id = t.category_id
    union all
    select null, i.id, null, null, i.name
    from public.receipt_items i
    union all
    select null, null, b.id, 0, b.place
    from public.split_bills b
    union all
    select null, null, b.id, l.line_no::integer, left(l.item ->> 'name', 200)
    from public.split_bills b
    cross join lateral jsonb_array_elements(
      case when jsonb_typeof(b.draft -> 'items') = 'array'
        then b.draft -> 'items' else '[]'::jsonb end
    ) with ordinality as l (item, line_no)
  ) as s
  where btrim(coalesce(s.content, '')) <> '';
$$;

-- Sources with no vector, or one made from older text.
create function public.ask_stale_sources(p_limit integer default 20)
returns table (
  transaction_id uuid,
  item_id uuid,
  bill_id uuid,
  line_no integer,
  content text,
  text_hash text
)
language sql
stable
security invoker
set search_path = ''
as $$
  select s.*
  from public.ask_sources() s
  where not exists (
    select 1 from public.search_embeddings e
    where e.text_hash = s.text_hash
      and (
        e.transaction_id = s.transaction_id
        or e.item_id = s.item_id
        or (e.bill_id = s.bill_id and e.line_no = s.line_no)
      )
  )
  limit least(greatest(p_limit, 1), 100);
$$;

-- Stores vectors, each only if its text is still what was embedded. Returns
-- how many were stored.
create function public.ask_store_embeddings(p_rows jsonb)
returns integer
language plpgsql
security invoker
set search_path = ''
as $$
declare
  r record;
  stored integer := 0;
begin
  for r in
    select s.*, x.embedding
    from jsonb_to_recordset(p_rows) as x (
      transaction_id uuid, item_id uuid, bill_id uuid, line_no integer,
      text_hash text, embedding text
    )
    join public.ask_sources() s
      on s.text_hash = x.text_hash
      and s.transaction_id is not distinct from x.transaction_id
      and s.item_id is not distinct from x.item_id
      and s.bill_id is not distinct from x.bill_id
      and s.line_no is not distinct from x.line_no
  loop
    delete from public.search_embeddings e
    where e.transaction_id = r.transaction_id
      or e.item_id = r.item_id
      or (e.bill_id = r.bill_id and e.line_no = r.line_no);
    insert into public.search_embeddings
      (transaction_id, item_id, bill_id, line_no, text_hash, embedding)
    values (
      r.transaction_id, r.item_id, r.bill_id, r.line_no, r.text_hash,
      r.embedding::extensions.vector
    )
    on conflict do nothing;
    stored := stored + 1;
  end loop;
  return stored;
end;
$$;

-- The entries a tool works on. An empty or null filter means no filter.
create function public.ask_entries(
  p_from date,
  p_to date,
  p_groups text[],
  p_categories text[],
  p_places text[]
)
returns table (
  id uuid,
  occurred_on date,
  created_at timestamptz,
  cents bigint,
  category text,
  grp text,
  place text,
  note text
)
language sql
stable
security invoker
set search_path = ''
as $$
  select t.id, t.occurred_on, t.created_at, t.amount_cents, c.name,
         c."group"::text, nullif(btrim(t.location), ''), t.note
  from public.transactions t
  join public.categories c on c.id = t.category_id
  where (p_from is null or t.occurred_on >= p_from)
    and (p_to is null or t.occurred_on <= p_to)
    and (coalesce(cardinality(p_groups), 0) = 0
      or c."group"::text = any (p_groups))
    and (coalesce(cardinality(p_categories), 0) = 0
      or lower(btrim(c.name)) in (
        select lower(btrim(x)) from unnest(p_categories) x
      ))
    and (coalesce(cardinality(p_places), 0) = 0
      or public.ask_place_key(t.location) in (
        select public.ask_place_key(x) from unnest(p_places) x
        union
        select lower(x) from unnest(p_places) x
      ));
$$;

-- With no groups and no categories, a total is spending: expenses, bills and
-- debt. Naming a category takes it whatever its group.
create function public.ask_spending_groups(p_groups text[], p_categories text[])
returns text[]
language sql
immutable
security invoker
set search_path = ''
as $$
  select case
    when coalesce(cardinality(p_groups), 0) > 0 then p_groups
    when coalesce(cardinality(p_categories), 0) > 0 then array[]::text[]
    else array['expenses', 'bills', 'debt']
  end;
$$;

create function public.ask_spending_total(
  p_from date,
  p_to date,
  p_groups text[] default '{}',
  p_categories text[] default '{}',
  p_places text[] default '{}'
)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with e as (
    select * from public.ask_entries(
      p_from, p_to,
      public.ask_spending_groups(p_groups, p_categories),
      p_categories, p_places
    )
  )
  select jsonb_build_object(
    'from', p_from,
    'to', p_to,
    'total_cents', coalesce((select sum(cents) from e), 0),
    'count', (select count(*) from e),
    'entry_ids', coalesce((
      select jsonb_agg(x.id order by x.occurred_on desc, x.created_at desc)
      from (
        select * from e order by occurred_on desc, created_at desc limit 200
      ) x
    ), '[]'::jsonb)
  );
$$;

create function public.ask_compare_periods(
  p_from date,
  p_to date,
  p_other_from date,
  p_other_to date,
  p_groups text[] default '{}',
  p_categories text[] default '{}',
  p_places text[] default '{}'
)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with r as (
    select
      public.ask_spending_total(
        p_from, p_to, p_groups, p_categories, p_places) as a,
      public.ask_spending_total(
        p_other_from, p_other_to, p_groups, p_categories, p_places) as b
  )
  select jsonb_build_object(
    'period', a - 'entry_ids',
    'other_period', b - 'entry_ids',
    'difference_cents',
      (a ->> 'total_cents')::bigint - (b ->> 'total_cents')::bigint,
    'percent_change', case when (b ->> 'total_cents')::bigint = 0 then null
      else round(
        ((a ->> 'total_cents')::numeric - (b ->> 'total_cents')::numeric)
          * 100 / (b ->> 'total_cents')::numeric, 1)
      end,
    'entry_ids', (a -> 'entry_ids') || (b -> 'entry_ids')
  )
  from r;
$$;

create function public.ask_breakdown(
  p_by text,
  p_from date,
  p_to date,
  p_groups text[] default '{}',
  p_categories text[] default '{}',
  p_places text[] default '{}'
)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with e as (
    select * from public.ask_entries(
      p_from, p_to,
      public.ask_spending_groups(p_groups, p_categories),
      p_categories, p_places
    )
  ),
  keyed as (
    select *, case p_by
      when 'category' then category
      when 'place' then public.ask_place_key(place)
      when 'month' then to_char(occurred_on, 'YYYY-MM')
    end as k
    from e
  ),
  totals as (
    select k,
      -- A place shows its newest spelling.
      case when p_by = 'place'
        then (array_agg(place order by occurred_on desc, created_at desc))[1]
        else k
      end as label,
      sum(cents) as cents, count(*) as n
    from keyed
    where k is not null
    group by k
  ),
  ranked as (
    select *, row_number() over (
      order by case when p_by = 'month' then k end desc, cents desc, k
    ) as pos
    from totals
  )
  select jsonb_build_object(
    'by', p_by,
    'from', p_from,
    'to', p_to,
    'rows', coalesce((
      select jsonb_agg(
        jsonb_build_object('name', label, 'total_cents', cents, 'count', n)
        order by pos)
      from ranked where pos <= 25
    ), '[]'::jsonb),
    'other_total_cents',
      coalesce((select sum(cents) from ranked where pos > 25), 0),
    'total_cents', coalesce((select sum(cents) from e), 0),
    'count', (select count(*) from e),
    'entries_without_place',
      case when p_by = 'place'
        then (select count(*) from e where place is null) else 0 end,
    'entry_ids', coalesce((
      select jsonb_agg(x.id order by x.occurred_on desc, x.created_at desc)
      from (
        select * from e order by occurred_on desc, created_at desc limit 200
      ) x
    ), '[]'::jsonb)
  );
$$;

-- At most 25 entries with their items, and how many there are in all.
create function public.ask_list_entries(
  p_from date default null,
  p_to date default null,
  p_groups text[] default '{}',
  p_categories text[] default '{}',
  p_places text[] default '{}',
  p_sort text default 'newest',
  p_limit integer default 25
)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with e as (
    select * from public.ask_entries(
      p_from, p_to, p_groups, p_categories, p_places)
  ),
  ranked as (
    select *, row_number() over (order by
      case when p_sort = 'largest' then cents end desc,
      case when p_sort = 'smallest' then cents end asc,
      case when p_sort = 'oldest' then occurred_on end asc,
      occurred_on desc, created_at desc, id
    ) as pos
    from e
  )
  select jsonb_build_object(
    'count', (select count(*) from e),
    'entries', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id,
        'date', r.occurred_on,
        'amount_cents', r.cents,
        'category', r.category,
        'group', r.grp,
        'place', r.place,
        'note', r.note,
        'items', coalesce((
          select jsonb_agg(jsonb_build_object(
            'name', i.name, 'price_cents', i.cents, 'my_part_cents', i.my_cents
          ) order by i.line_no)
          from public.receipt_items i
          where i.transaction_id = r.id and i.line_no <= 40
        ), '[]'::jsonb)
      ) order by r.pos)
      from ranked r
      where r.pos <= least(greatest(p_limit, 1), 25)
    ), '[]'::jsonb)
  );
$$;

-- Keyword and vector matches over entries, items and group bill lines, one
-- result per entry or unlogged bill. A bill that was logged counts as its
-- entry: linked by split_bill_id, or (for entries logged before the link)
-- same place, amount equal to the user's share and dates within 7 days.
-- "strong" is at least half the words or similarity of p_strong; "weak" is
-- any word or p_floor.
create function public.ask_search_log(
  p_query text,
  p_embedding text default null,
  p_from date default null,
  p_to date default null,
  p_strong double precision default 0.8,
  p_floor double precision default 0.75,
  p_limit integer default 8
)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with words as (
    select distinct w
    from regexp_split_to_table(lower(p_query), '[^[:alnum:]]+') w
    where length(w) >= 3 and w not in (
      'the', 'and', 'that', 'this', 'for', 'with', 'from', 'was', 'were',
      'did', 'had', 'have', 'what', 'when', 'where', 'which', 'some',
      'something', 'last', 'time', 'place', 'restaurant', 'shop', 'store'
    )
  ),
  bills as (
    select b.id, b.group_id, b.place, b.occurred_on, b.total_cents,
           coalesce(mine.cents, 0) as my_cents,
           coalesce(linked.id, guessed.id) as entry_id
    from public.split_bills b
    left join lateral (
      select s.cents
      from public.split_bill_shares s
      join public.split_people p on p.id = s.person_id and p.is_me
      where s.bill_id = b.id
    ) mine on true
    left join lateral (
      select t.id from public.transactions t
      where t.split_bill_id = b.id
      order by t.occurred_on, t.created_at
      limit 1
    ) linked on true
    left join lateral (
      select t.id from public.transactions t
      where t.split_bill_id is null
        and btrim(b.place) <> ''
        and public.ask_place_key(t.location) = public.ask_place_key(b.place)
        and t.amount_cents = mine.cents
        and abs(t.occurred_on - b.occurred_on) <= 7
      order by abs(t.occurred_on - b.occurred_on), t.id
      limit 1
    ) guessed on true
  ),
  sources as (
    select
      coalesce(s.transaction_id, i.transaction_id, b.entry_id, s.bill_id)
        as result_id,
      coalesce(s.transaction_id, i.transaction_id, b.entry_id) as entry_id,
      case when b.entry_id is null then s.bill_id end as split_id,
      s.content,
      -- Only an item or bill line is worth naming as what matched.
      case when s.item_id is not null or s.line_no > 0 then s.content end
        as line,
      i.my_cents as line_my_cents,
      case when p_embedding is null or e.embedding is null then null
        else 1 - (e.embedding operator(extensions.<=>)
          p_embedding::extensions.vector)
      end as similarity
    from public.ask_sources() s
    left join public.receipt_items i on i.id = s.item_id
    left join bills b on b.id = s.bill_id
    left join public.search_embeddings e
      on e.text_hash = s.text_hash
      and (
        e.transaction_id = s.transaction_id
        or e.item_id = s.item_id
        or (e.bill_id = s.bill_id and e.line_no = s.line_no)
      )
  ),
  hits as (
    select s.*,
      array(
        select w from words
        -- A word start, so "fish" doesn't find "catfishing".
        where lower(s.content) ~ ('\m' || w)
      ) as found
    from sources s
  ),
  keywords as (
    select h.result_id, count(distinct f.w)::double precision as n
    from hits h
    cross join lateral unnest(h.found) as f (w)
    group by h.result_id
  ),
  results as (
    select h.entry_id, h.split_id,
      coalesce(max(k.n) / nullif((select count(*) from words), 0), 0)
        as keyword,
      max(similarity) as similarity,
      (array_agg(line order by
        cardinality(found) desc, similarity desc nulls last
      ) filter (where line is not null and (
        cardinality(found) > 0 or coalesce(similarity >= p_floor, false)
      )))[1] as matched,
      (array_agg(line_my_cents order by
        cardinality(found) desc, similarity desc nulls last
      ) filter (where line is not null and (
        cardinality(found) > 0 or coalesce(similarity >= p_floor, false)
      )))[1] as matched_my_cents
    from hits h
    left join keywords k on k.result_id = h.result_id
    group by h.entry_id, h.split_id
  ),
  matches as (
    select r.*,
      r.keyword >= 0.5 or coalesce(r.similarity >= p_strong, false) as strong,
      coalesce(t.occurred_on, b.occurred_on) as date,
      coalesce(nullif(btrim(t.location), ''), nullif(b.place, '')) as place,
      t.amount_cents, c.name as category,
      b.group_id, b.my_cents, b.total_cents
    from results r
    left join public.transactions t on t.id = r.entry_id
    left join public.categories c on c.id = t.category_id
    left join bills b
      on b.id = coalesce(r.split_id, t.split_bill_id)
    where (r.keyword > 0 or coalesce(r.similarity >= p_floor, false))
      and (p_from is null
        or coalesce(t.occurred_on, b.occurred_on) >= p_from)
      and (p_to is null or coalesce(t.occurred_on, b.occurred_on) <= p_to)
    order by strong desc, keyword desc, similarity desc nulls last, date desc
    limit least(greatest(p_limit, 1), 10)
  )
  select jsonb_build_object('matches', coalesce(jsonb_agg(
    jsonb_strip_nulls(jsonb_build_object(
      'type', case when m.entry_id is null then 'split' else 'entry' end,
      'id', coalesce(m.entry_id, m.split_id),
      'group_id', case when m.entry_id is null then m.group_id end,
      'date', m.date,
      'place', m.place,
      'place_key', public.ask_place_key(m.place),
      'amount_cents', m.amount_cents,
      'category', m.category,
      'my_share_cents', case when m.entry_id is null then m.my_cents end,
      'bill_total_cents', m.total_cents,
      'matched_item', m.matched,
      'matched_item_my_part_cents', m.matched_my_cents,
      'strength', case when m.strong then 'strong' else 'weak' end,
      'similarity', round(m.similarity::numeric, 3)
    ))
    order by m.strong desc, m.keyword desc, m.similarity desc nulls last,
      m.date desc
  ), '[]'::jsonb))
  from matches m;
$$;

revoke all on function
  public.ask_begin(),
  public.ask_finish(uuid, text, text, integer, integer, integer),
  public.ask_place_key(text),
  public.ask_sources(),
  public.ask_stale_sources(integer),
  public.ask_store_embeddings(jsonb),
  public.ask_entries(date, date, text[], text[], text[]),
  public.ask_spending_groups(text[], text[]),
  public.ask_spending_total(date, date, text[], text[], text[]),
  public.ask_compare_periods(date, date, date, date, text[], text[], text[]),
  public.ask_breakdown(text, date, date, text[], text[], text[]),
  public.ask_list_entries(date, date, text[], text[], text[], text, integer),
  public.ask_search_log(
    text, text, date, date, double precision, double precision, integer)
from public, anon;

grant execute on function
  public.ask_begin(),
  public.ask_finish(uuid, text, text, integer, integer, integer),
  public.ask_place_key(text),
  public.ask_sources(),
  public.ask_stale_sources(integer),
  public.ask_store_embeddings(jsonb),
  public.ask_entries(date, date, text[], text[], text[]),
  public.ask_spending_groups(text[], text[]),
  public.ask_spending_total(date, date, text[], text[], text[]),
  public.ask_compare_periods(date, date, date, date, text[], text[], text[]),
  public.ask_breakdown(text, date, date, text[], text[], text[]),
  public.ask_list_entries(date, date, text[], text[], text[], text, integer),
  public.ask_search_log(
    text, text, date, date, double precision, double precision, integer)
to authenticated;
