-- Fitness (lifting): exercises, workouts and the sets logged in them.
-- One user, but every row is still scoped to auth.uid().
-- Ids are made on the phone, so a workout saved twice (a retry after a
-- dropped connection) lands once.

create table public.fitness_exercises (
  id uuid primary key,
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  -- The variation is part of the name: "Iso cable rear delts" and
  -- "Rear delts" are different exercises with their own history.
  name text not null check (char_length(btrim(name)) between 1 and 80),
  created_at timestamptz not null default now(),
  unique (id, user_id)
);

create unique index fitness_exercises_user_name_idx
  on public.fitness_exercises (user_id, lower(btrim(name)));

create table public.fitness_workouts (
  id uuid primary key,
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  day_type text not null
    check (day_type in ('push', 'pull', 'legs', 'arms', 'upper', 'lower')),
  started_at timestamptz not null,
  finished_at timestamptz not null,
  created_at timestamptz not null default now(),
  unique (id, user_id)
);

create index fitness_workouts_user_started_idx
  on public.fitness_workouts (user_id, started_at desc);

create table public.fitness_sets (
  id uuid primary key,
  user_id uuid not null default auth.uid(),
  workout_id uuid not null,
  exercise_id uuid not null,
  -- Where the exercise sat in the workout, then where the set sat in it.
  exercise_position integer not null check (exercise_position >= 0),
  position integer not null check (position >= 0),
  -- Pounds; halves and quarters happen on some machines.
  weight numeric(7, 2) not null check (weight >= 0 and weight < 100000),
  reps integer not null check (reps between 0 and 999),
  note text not null default '' check (char_length(note) <= 200),
  foreign key (workout_id, user_id)
    references public.fitness_workouts (id, user_id) on delete cascade,
  foreign key (exercise_id, user_id)
    references public.fitness_exercises (id, user_id) on delete restrict
);

create index fitness_sets_workout_user_idx
  on public.fitness_sets (workout_id, user_id);
create index fitness_sets_exercise_user_idx
  on public.fitness_sets (exercise_id, user_id);

alter table public.fitness_exercises enable row level security;
alter table public.fitness_workouts enable row level security;
alter table public.fitness_sets enable row level security;

revoke all on public.fitness_exercises, public.fitness_workouts,
  public.fitness_sets from anon;
grant select, insert, update, delete on public.fitness_exercises,
  public.fitness_workouts, public.fitness_sets to authenticated;

create policy "Own fitness exercises: all" on public.fitness_exercises
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "Own fitness workouts: all" on public.fitness_workouts
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "Own fitness sets: all" on public.fitness_sets
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Saves one finished workout whole: its new exercises, the workout and its
-- sets, replacing any sets saved for it before. Runs as the caller, so RLS
-- still applies to every row.
create function public.save_workout(p_workout jsonb)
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

  insert into public.fitness_workouts (id, day_type, started_at, finished_at)
  values (
    w_id,
    p_workout ->> 'day_type',
    (p_workout ->> 'started_at')::timestamptz,
    (p_workout ->> 'finished_at')::timestamptz
  )
  on conflict (id) do update set
    day_type = excluded.day_type,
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
