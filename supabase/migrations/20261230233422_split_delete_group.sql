-- Deletes a group and its bills in one step, so a failure can't leave a group
-- with its bills gone.

-- Bills go first: a person can't be deleted while a bill still points at them.
-- Runs as the caller, so row-level security limits it to their own rows.
create or replace function public.delete_split_group(p_id uuid)
returns void
language sql
security invoker
set search_path = ''
as $$
  delete from public.split_bills where group_id = p_id;
  delete from public.split_groups where id = p_id;
$$;

revoke execute on function public.delete_split_group(uuid) from public, anon;
grant execute on function public.delete_split_group(uuid) to authenticated;
