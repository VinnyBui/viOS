-- Caps receipt scanning at 20 a day per person, since every scan costs money.

create table public.scan_usage (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create index scan_usage_user_created_idx
  on public.scan_usage (user_id, created_at);

alter table public.scan_usage enable row level security;
revoke all on public.scan_usage from anon, authenticated;
grant select on public.scan_usage to authenticated;

create policy "Own scan usage: select" on public.scan_usage
  for select to authenticated using ((select auth.uid()) = user_id);

-- Checks the limit and records the scan, in one step. Security definer because
-- the caller can't write scan_usage. Takes no user id. The lock makes one
-- user's parallel calls queue, so each counts the ones before it. Days are
-- UTC, as in ask_begin.
-- Returns {"id": …} or {"error": "daily_limit"}.
create function public.scan_begin()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  used integer;
  new_id uuid;
begin
  if uid is null then
    raise exception 'not signed in' using errcode = 'insufficient_privilege';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('scan_begin:' || uid, 0));

  select count(*) into used from public.scan_usage
  where user_id = uid
    and created_at >= date_trunc('day', now(), 'UTC');
  if used >= 20 then
    return jsonb_build_object('error', 'daily_limit');
  end if;

  insert into public.scan_usage (user_id) values (uid) returning id into new_id;
  return jsonb_build_object('id', new_id);
end;
$$;

revoke all on function public.scan_begin() from public, anon;
grant execute on function public.scan_begin() to authenticated;
