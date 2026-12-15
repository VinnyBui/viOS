-- Merges exercise p_from into p_into, both the caller's own: p_from's sets
-- move onto p_into and p_from is deleted. p_into keeps its name, tags and
-- library link. In a workout that had both, p_into takes the earlier slot and
-- the sets follow in the order they were done. Returns p_into. Runs as the
-- caller, so RLS keeps it to the caller's own rows.
create function public.merge_exercise(p_from uuid, p_into uuid)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if p_from is null or p_into is null or p_from = p_into then
    raise exception 'two different exercises are required'
      using errcode = '22023';
  end if;

  if (
    select count(*)
    from public.fitness_exercises
    where id in (p_from, p_into)
  ) <> 2 then
    raise exception 'exercise not found' using errcode = 'P0002';
  end if;

  with c as (
    select s.id, s.workout_id, s.exercise_position as old_ep,
           s.position as old_pos
    from public.fitness_sets s
    where s.exercise_id in (p_from, p_into)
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
  set exercise_id = p_into,
      exercise_position = coalesce(r.ep, s.exercise_position),
      position = coalesce(r.pos, s.position)
  from c
  left join renumbered r on r.id = c.id
  where s.id = c.id;

  delete from public.fitness_exercises where id = p_from;

  return p_into;
end;
$$;

revoke all on function public.merge_exercise(uuid, uuid) from public, anon;
grant execute on function public.merge_exercise(uuid, uuid) to authenticated;
