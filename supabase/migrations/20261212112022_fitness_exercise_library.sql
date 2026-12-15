-- Exercise library: each exercise can be linked to an entry of the bundled
-- catalogue (free-exercise-db ids, the app ships the list), or marked as the
-- user's own and tagged with muscles. Everything stays per user.

alter table public.fitness_exercises
  -- The catalogue entry it's linked to; null means not linked.
  add column catalog_id text
    check (catalog_id ~ '^[A-Za-z0-9_-]{1,120}$'),
  -- The user's own primary muscles, as catalogue muscle ids. For a custom
  -- exercise its tags; for a linked one, empty means "use the catalogue's"
  -- and anything else is the user's correction.
  add column muscles text[] not null default '{}'
    check (
      cardinality(muscles) <= 17
      and muscles <@ array[
        'abdominals', 'abductors', 'adductors', 'biceps', 'calves', 'chest',
        'forearms', 'glutes', 'hamstrings', 'lats', 'lower back',
        'middle back', 'neck', 'quadriceps', 'shoulders', 'traps', 'triceps'
      ]::text[]
    ),
  -- True once the user says it's their own. False with no catalog_id means
  -- not decided yet (the matching list).
  add column custom boolean not null default false,
  -- An exercise is either the user's own or linked to the library, never both.
  add constraint fitness_exercises_custom_or_linked
    check (not (custom and catalog_id is not null));

create unique index fitness_exercises_user_catalog_idx
  on public.fitness_exercises (user_id, catalog_id)
  where catalog_id is not null;

-- save_workout now also takes catalog_id, muscles and custom per exercise.
-- An upload never overwrites muscles or custom, never unlinks, and never
-- renames a linked exercise (the phone may hold a name from before it was
-- linked). A new exercise whose catalogue entry the user already has joins
-- that exercise, the same way a name they already have does.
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
  insert into public.fitness_exercises (id, name, catalog_id, muscles, custom)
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

-- Links an exercise to catalogue entry p_catalog_id under its name p_name.
-- Any other exercise of the caller's already linked to that entry, or
-- already called p_name, merges with it: one is kept (the one already
-- linked, else the one done most recently), the others' sets move onto it
-- and they are deleted. In a workout that had several of them, the kept
-- exercise takes the earliest slot and their sets follow in the order they
-- were done. Returns the kept exercise's id. Runs as the caller, so RLS keeps
-- it to the caller's own rows.
create function public.link_exercise(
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
