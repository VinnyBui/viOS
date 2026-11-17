-- Deletes an exercise made by mistake, with every set logged under it.
-- Workouts left with no sets go too. Runs as the caller, so RLS keeps it to
-- the owner's own rows.
create function public.delete_exercise(p_exercise_id uuid)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  touched uuid[];
begin
  select coalesce(array_agg(distinct workout_id), '{}')
  into touched
  from public.fitness_sets
  where exercise_id = p_exercise_id;

  delete from public.fitness_sets where exercise_id = p_exercise_id;
  delete from public.fitness_exercises where id = p_exercise_id;

  delete from public.fitness_workouts w
  where w.id = any(touched)
    and not exists (
      select 1 from public.fitness_sets s where s.workout_id = w.id
    );
end;
$$;

revoke all on function public.delete_exercise(uuid) from public, anon;
grant execute on function public.delete_exercise(uuid) to authenticated;
