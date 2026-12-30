-- scan_begin and scan_usage. Run through run.sh, after ask_test.sql, which
-- defines eq.

insert into auth.users values
  ('00000000-0000-0000-0000-0000000000e1'),
  ('00000000-0000-0000-0000-0000000000e2');
-- Yesterday's scans, in UTC, don't count today.
insert into public.scan_usage (user_id, created_at)
select '00000000-0000-0000-0000-0000000000e1',
       date_trunc('day', now(), 'UTC') - interval '1 second'
from generate_series(1, 20);

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
select eq(
  (select count(*) from generate_series(1, 20) n
     where public.scan_begin() ? 'id'),
  20::bigint, '20 scans');
select eq(public.scan_begin(), '{"error":"daily_limit"}'::jsonb, '21st');
select eq((select count(*) from public.scan_usage), 40::bigint,
  'refused scan not recorded');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e2';
select eq(public.scan_begin() ? 'id', true, 'limit is per person');
select eq((select count(*) from public.scan_usage), 1::bigint,
  'own rows only');

do $$
declare sql text;
begin
  foreach sql in array array[
    'insert into public.scan_usage (user_id) values (auth.uid())',
    'update public.scan_usage set created_at = now() - interval ''2 days''',
    'delete from public.scan_usage'
  ] loop
    begin
      execute sql;
      raise exception 'FAIL: allowed %', sql;
    exception when insufficient_privilege then null;
    end;
  end loop;
end $$;

set request.jwt.claim.sub = '';
do $$ begin
  perform public.scan_begin();
  raise exception 'FAIL: scan_begin ran without a user';
exception when insufficient_privilege then null;
end $$;

reset role;
set role anon;
do $$ begin
  perform public.scan_begin();
  raise exception 'FAIL: anon ran scan_begin';
exception when insufficient_privilege then null;
end $$;
reset role;
