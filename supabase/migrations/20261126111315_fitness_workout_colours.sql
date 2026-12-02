-- A colour for each workout name, so "Back day" is the same colour on the
-- list, the week ring and its own screen, and never shifts when older
-- workouts are renamed or deleted. palette_index counts into the app's six
-- workout colours; the app gives them out in order of first use.

create table public.fitness_workout_colours (
  user_id uuid not null default auth.uid()
    references auth.users (id) on delete cascade,
  -- The workout name, trimmed and lowercased.
  name_key text not null
    check (char_length(name_key) between 1 and 60 and name_key = lower(btrim(name_key))),
  palette_index integer not null check (palette_index between 0 and 5),
  primary key (user_id, name_key)
);

alter table public.fitness_workout_colours enable row level security;

revoke all on public.fitness_workout_colours from anon;
grant select, insert, update, delete on public.fitness_workout_colours
  to authenticated;

create policy "Own fitness workout colours: all"
  on public.fitness_workout_colours
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Colours for the names already in use, oldest name first, per user.
insert into public.fitness_workout_colours (user_id, name_key, palette_index)
select user_id,
       name_key,
       ((row_number() over (partition by user_id order by first_at)) - 1)::integer % 6
from (
  select user_id, lower(btrim(name)) as name_key, min(started_at) as first_at
  from public.fitness_workouts
  group by user_id, lower(btrim(name))
) names;
