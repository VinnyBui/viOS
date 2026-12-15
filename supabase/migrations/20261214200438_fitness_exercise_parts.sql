-- The chest and shoulder parts the user picks for their own exercises. Library
-- exercises get theirs from the bundled catalogue. Row-level security on
-- fitness_exercises already covers the column.

alter table public.fitness_exercises
  -- Empty means "use the catalogue entry's part", if there is one.
  add column parts text[] not null default '{}'
    check (
      cardinality(parts) <= 6
      and parts <@ array[
        'upper chest', 'mid chest', 'lower chest',
        'front delts', 'side delts', 'rear delts'
      ]::text[]
    );

-- save_workout now also takes parts per exercise. Like muscles, an upload only
-- sets them on a new exercise and never overwrites them.
create or replace function public.save_workout(p_workout jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  w_id uuid := (p_workout ->> 'id')::uuid;
  -- incoming exercise id -> the id to use for it
  remap jsonb;
begin
  -- Row-level security limits fitness_exercises to the caller's own rows, so
  -- a match is always the caller's exercise.
  select coalesce(
    jsonb_object_agg(
      i.id::text,
      coalesce(
        (select x.id from public.fitness_exercises x
          where x.id <> i.id and lower(btrim(x.name)) = lower(i.name)),
        (select x.id from public.fitness_exercises x
          where i.catalog_id is not null
            and x.catalog_id = i.catalog_id
            and x.id <> i.id
            and not exists (
              select 1 from public.fitness_exercises y where y.id = i.id
            )),
        i.id
      )
    ),
    '{}'::jsonb
  )
  into remap
  from (
    select
      (e ->> 'id')::uuid as id,
      btrim(e ->> 'name') as name,
      nullif(e ->> 'catalog_id', '') as catalog_id
    from jsonb_array_elements(p_workout -> 'exercises') as e
  ) as i;

  -- Only exercises that kept their own id are new or renamed.
  insert into public.fitness_exercises
    (id, name, catalog_id, muscles, parts, custom)
  select
    (e ->> 'id')::uuid,
    btrim(e ->> 'name'),
    case
      when coalesce((e ->> 'custom')::boolean, false) then null
      else nullif(e ->> 'catalog_id', '')
    end,
    coalesce(
      array(select jsonb_array_elements_text(e -> 'muscles')),
      '{}'::text[]
    ),
    coalesce(
      array(select jsonb_array_elements_text(e -> 'parts')),
      '{}'::text[]
    ),
    coalesce((e ->> 'custom')::boolean, false)
  from jsonb_array_elements(p_workout -> 'exercises') as e
  where (remap ->> (e ->> 'id'))::uuid = (e ->> 'id')::uuid
  on conflict (id) do update set
    name = case
      when public.fitness_exercises.catalog_id is null then excluded.name
      else public.fitness_exercises.name
    end,
    -- Fills a missing link, unless the exercise is the user's own or another
    -- exercise already has that entry.
    catalog_id = coalesce(
      public.fitness_exercises.catalog_id,
      case when not public.fitness_exercises.custom and not exists (
        select 1 from public.fitness_exercises y
        where y.catalog_id = excluded.catalog_id
      ) then excluded.catalog_id end
    );

  -- An incoming exercise that joined an existing unlinked one by name brings
  -- its link along, if no other exercise has that entry.
  update public.fitness_exercises x
  set catalog_id = i.catalog_id
  from (
    select
      (remap ->> (e ->> 'id'))::uuid as target,
      nullif(e ->> 'catalog_id', '') as catalog_id
    from jsonb_array_elements(p_workout -> 'exercises') as e
    where (remap ->> (e ->> 'id'))::uuid <> (e ->> 'id')::uuid
  ) as i
  where x.id = i.target
    and x.catalog_id is null
    and not x.custom
    and i.catalog_id is not null
    and not exists (
      select 1 from public.fitness_exercises y
      where y.catalog_id = i.catalog_id
    );

  insert into public.fitness_workouts (id, name, started_at, finished_at)
  values (
    w_id,
    btrim(p_workout ->> 'name'),
    (p_workout ->> 'started_at')::timestamptz,
    (p_workout ->> 'finished_at')::timestamptz
  )
  on conflict (id) do update set
    name = excluded.name,
    started_at = excluded.started_at,
    finished_at = excluded.finished_at;

  delete from public.fitness_sets where workout_id = w_id;

  insert into public.fitness_sets
    (id, workout_id, exercise_id, exercise_position, position, weight, reps,
     note)
  select
    (s ->> 'id')::uuid,
    w_id,
    coalesce((remap ->> (s ->> 'exercise_id'))::uuid,
             (s ->> 'exercise_id')::uuid),
    (s ->> 'exercise_position')::integer,
    (s ->> 'position')::integer,
    (s ->> 'weight')::numeric,
    (s ->> 'reps')::integer,
    coalesce(s ->> 'note', '')
  from jsonb_array_elements(p_workout -> 'sets') as s;
end;
$$;

revoke all on function public.save_workout(jsonb) from public, anon;
grant execute on function public.save_workout(jsonb) to authenticated;

-- link_exercise as before, plus: when the kept exercise has no parts of its
-- own, it takes those of the exercises merged into it.
create or replace function public.link_exercise(
  p_exercise_id uuid,
  p_catalog_id text,
  p_name text
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_name text := btrim(p_name);
  v_all uuid[];
  v_kept uuid;
begin
  if p_catalog_id is null or v_name is null or v_name = '' then
    raise exception 'catalogue id and name are required'
      using errcode = '22023';
  end if;

  select array_agg(x.id)
  into v_all
  from (
    select id from public.fitness_exercises
    where id = p_exercise_id
       or catalog_id = p_catalog_id
       or lower(btrim(name)) = lower(v_name)
    for update
  ) as x;

  if v_all is null or not (p_exercise_id = any(v_all)) then
    raise exception 'exercise not found' using errcode = 'P0002';
  end if;

  select x.id
  into v_kept
  from public.fitness_exercises x
  left join lateral (
    select max(w.started_at) as last_done
    from public.fitness_sets s
    join public.fitness_workouts w on w.id = s.workout_id
    where s.exercise_id = x.id
  ) as l on true
  where x.id = any(v_all)
  order by
    (x.catalog_id is not distinct from p_catalog_id) desc,
    (x.id <> p_exercise_id and x.catalog_id is not null) desc,
    l.last_done desc nulls last,
    (x.id = p_exercise_id) desc
  limit 1;

  if cardinality(v_all) > 1 then
    -- Before the others are deleted.
    update public.fitness_exercises k
    set parts = array(
      select distinct p.part
      from public.fitness_exercises x
      cross join lateral unnest(x.parts) as p(part)
      where x.id = any(v_all)
    )
    where k.id = v_kept and cardinality(k.parts) = 0;

    -- Old slots are read before the update, so one statement can move and
    -- renumber.
    with c as (
      select s.id, s.workout_id, s.exercise_position as old_ep,
             s.position as old_pos
      from public.fitness_sets s
      where s.exercise_id = any(v_all)
    ),
    shared as (
      select workout_id, min(old_ep) as ep
      from c
      group by workout_id
      having count(distinct old_ep) > 1
    ),
    renumbered as (
      select c.id, sh.ep,
             row_number() over (
               partition by c.workout_id order by c.old_ep, c.old_pos
             ) - 1 as pos
      from c
      join shared sh using (workout_id)
    )
    update public.fitness_sets s
    set exercise_id = v_kept,
        exercise_position = coalesce(r.ep, s.exercise_position),
        position = coalesce(r.pos, s.position)
    from c
    left join renumbered r on r.id = c.id
    where s.id = c.id;

    delete from public.fitness_exercises
    where id = any(v_all) and id <> v_kept;
  end if;

  update public.fitness_exercises
  set catalog_id = p_catalog_id,
      name = v_name,
      custom = false
  where id = v_kept;

  return v_kept;
end;
$$;

revoke all on function public.link_exercise(uuid, text, text)
  from public, anon;
grant execute on function public.link_exercise(uuid, text, text)
  to authenticated;
