-- save_workout aborted the whole workout when it carried a new exercise id
-- for a name the user already has (the unique index on lower(btrim(name))),
-- for instance an exercise made on another phone or from a stale list. The
-- workout then failed to upload on every try.
--
-- Now an exercise whose name already exists keeps the existing id, and the
-- sets that used the incoming id follow it.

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
    jsonb_object_agg(e ->> 'id', coalesce(x.id, (e ->> 'id')::uuid)),
    '{}'::jsonb
  )
  into remap
  from jsonb_array_elements(p_workout -> 'exercises') as e
  left join public.fitness_exercises x
    on lower(btrim(x.name)) = lower(btrim(e ->> 'name'))
   and x.id <> (e ->> 'id')::uuid;

  -- Only exercises that kept their own id are new or renamed.
  insert into public.fitness_exercises (id, name)
  select (e ->> 'id')::uuid, btrim(e ->> 'name')
  from jsonb_array_elements(p_workout -> 'exercises') as e
  where (remap ->> (e ->> 'id'))::uuid = (e ->> 'id')::uuid
  on conflict (id) do update set name = excluded.name;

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
