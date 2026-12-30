-- delete_split_group: own rows only, all or nothing. Run through run.sh, after
-- ask_test.sql, which defines eq.

insert into auth.users values
  ('00000000-0000-0000-0000-0000000000d1'),
  ('00000000-0000-0000-0000-0000000000d2');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d1';
insert into public.split_groups (id, name) values
  ('d1000000-0000-0000-0000-000000000001', 'Trip'),
  ('d1000000-0000-0000-0000-000000000002', 'Kept');
insert into public.split_people (id, group_id, is_me, name) values
  ('d2000000-0000-0000-0000-000000000001',
   'd1000000-0000-0000-0000-000000000001', true, ''),
  ('d2000000-0000-0000-0000-000000000002',
   'd1000000-0000-0000-0000-000000000002', true, '');
select public.save_split_bill(
  null, g, p, 'Bistro', '2026-12-01', '{}',
  jsonb_build_array(jsonb_build_object('person', p, 'cents', 100)))
from (values
  ('d1000000-0000-0000-0000-000000000001'::uuid,
   'd2000000-0000-0000-0000-000000000001'::uuid),
  ('d1000000-0000-0000-0000-000000000002',
   'd2000000-0000-0000-0000-000000000002')
) as t (g, p);

reset role;
create function public.count_split(p_group uuid) returns text
language sql security invoker as $$
  select concat_ws('/',
    (select count(*) from public.split_groups where id = p_group),
    (select count(*) from public.split_people where group_id = p_group),
    (select count(*) from public.split_bills where group_id = p_group),
    (select count(*) from public.split_bill_shares s
       join public.split_people p on p.id = s.person_id
       where p.group_id = p_group));
$$;
set role authenticated;

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d2';
select public.delete_split_group('d1000000-0000-0000-0000-000000000001');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d1';
select eq(public.count_split('d1000000-0000-0000-0000-000000000001'),
  '1/1/1/1', 'another user''s group untouched');

reset role;
create function public.fail_delete() returns trigger language plpgsql as
  $$ begin raise exception 'halfway'; end $$;
create trigger fail_delete before delete on public.split_groups
  for each row execute function public.fail_delete();
set role authenticated;
do $$ begin
  perform public.delete_split_group('d1000000-0000-0000-0000-000000000001');
  raise exception 'FAIL: delete went through';
exception when raise_exception then
  if sqlerrm <> 'halfway' then raise; end if;
end $$;
select eq(public.count_split('d1000000-0000-0000-0000-000000000001'),
  '1/1/1/1', 'all or nothing');
reset role;
drop trigger fail_delete on public.split_groups;
drop function public.fail_delete();

set role authenticated;
select public.delete_split_group('d1000000-0000-0000-0000-000000000001');
select eq(public.count_split('d1000000-0000-0000-0000-000000000001'),
  '0/0/0/0', 'group gone');
select eq(public.count_split('d1000000-0000-0000-0000-000000000002'),
  '1/1/1/1', 'other group kept');
select public.delete_split_group('d1000000-0000-0000-0000-000000000001');

reset role;
set role anon;
do $$ begin
  perform public.delete_split_group('d1000000-0000-0000-0000-000000000002');
  raise exception 'FAIL: anon ran delete_split_group';
exception when insufficient_privilege then null;
end $$;
reset role;
drop function public.count_split(uuid);
