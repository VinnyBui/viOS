-- Workouts are named by the owner ("Back and biceps") instead of picking one
-- of six day types. The tables held no rows when this ran.

alter table public.fitness_workouts drop column day_type;

alter table public.fitness_workouts
  add column name text not null
    check (char_length(btrim(name)) between 1 and 60);

create or replace function public.save_workout(p_workout jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  w_id uuid := (p_workout ->> 'id')::uuid;
begin
  insert into public.fitness_exercises (id, name)
  select (e ->> 'id')::uuid, btrim(e ->> 'name')
  from jsonb_array_elements(p_workout -> 'exercises') as e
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
    (s ->> 'exercise_id')::uuid,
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
