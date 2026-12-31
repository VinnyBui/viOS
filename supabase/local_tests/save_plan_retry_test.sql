-- save_plan sent twice, as after a slow save. Run through run.sh, after
-- ask_test.sql, which defines eq.

insert into auth.users values
  ('00000000-0000-0000-0000-0000000000f1'),
  ('00000000-0000-0000-0000-0000000000f2');
set role authenticated;

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f2';
insert into public.categories (id, "group", name) values
  ('f2000000-0000-0000-0000-000000000001', 'expenses', 'Pets');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f1';
create function pg_temp.save(
  p_name text, p_cents bigint, p_icon text, p_new_id uuid default null,
  p_month date default '2026-12-01')
returns void language sql as $$
  select public.save_plan(p_month, jsonb_build_array(jsonb_build_object(
    'id', null, 'new_id', p_new_id, 'group', 'expenses', 'name', p_name,
    'icon', p_icon, 'sort_order', 1, 'amount_cents', p_cents,
    'removed', false)), '2026-12-31');
$$;
create function pg_temp.plan(p_month date default '2026-12-01')
returns text language sql as $$
  select string_agg(c.name || ' ' || c.icon || ' ' || b.amount_cents, ', '
                    order by c.name)
  from public.category_budgets b
  join public.categories c on c.id = b.category_id
  where b.effective_month = p_month and not b.removed;
$$;

-- With the phone's id, whatever changed between the tries.
select pg_temp.save('Pets', 5000, 'misc', 'f1000000-0000-0000-0000-000000000001');
select pg_temp.save('Pets', 5000, 'misc', 'f1000000-0000-0000-0000-000000000001');
select eq(pg_temp.plan(), 'Pets misc 5000', 'the same save twice');
select pg_temp.save('Vet', 6000, 'health', 'f1000000-0000-0000-0000-000000000001');
select eq(pg_temp.plan(), 'Vet health 6000', 'the latest name, icon and amount');

-- Without it, from an older version of the app.
select pg_temp.save('Gym', 1000, 'misc');
select pg_temp.save(' gym ', 2000, 'misc');
select eq(pg_temp.plan(), 'Gym misc 2000, Vet health 6000', 'matched by name');

-- Renamed between tries, with another new one taking the old name.
select public.save_plan('2026-12-01', '[
  {"id": null, "new_id": "f1000000-0000-0000-0000-000000000002",
   "group": "expenses", "name": "Vet", "icon": "misc", "sort_order": 1,
   "amount_cents": 700},
  {"id": null, "new_id": "f1000000-0000-0000-0000-000000000001",
   "group": "expenses", "name": "Pets", "icon": "health", "sort_order": 2,
   "amount_cents": 6000}]', '2026-12-31');
select eq(pg_temp.plan(), 'Gym misc 2000, Pets health 6000, Vet misc 700',
  'a new category doesn''t take the other''s place');

-- A saved one is renamed in the same save that adds a new one.
select public.save_plan('2026-12-01', '[
  {"id": null, "new_id": "f1000000-0000-0000-0000-000000000003",
   "group": "expenses", "name": "Pets", "icon": "misc", "sort_order": 1,
   "amount_cents": 800},
  {"id": "f1000000-0000-0000-0000-000000000001", "details": true,
   "budget": false, "name": "Dog", "icon": "health", "sort_order": 2}]',
  '2026-12-31');
select eq(pg_temp.plan(),
  'Dog health 6000, Gym misc 2000, Pets misc 800, Vet misc 700',
  'a renamed category is not mistaken for the new one');

-- Removed, then added back in a save sent twice: past months keep its look.
select public.save_plan('2026-12-01', '[
  {"id": "f1000000-0000-0000-0000-000000000001", "details": false,
   "budget": true, "amount_cents": 6000, "removed": true}]', '2026-12-31');
select pg_temp.save('dog', 900, 'misc', 'f1000000-0000-0000-0000-000000000004');
select pg_temp.save('dog', 950, 'misc', 'f1000000-0000-0000-0000-000000000004');
select eq(pg_temp.plan(),
  'Dog health 950, Gym misc 2000, Pets misc 800, Vet misc 700',
  'one coming back keeps its name and icon through a retry');

-- A past month, whose save also pins the month after it.
select pg_temp.save('Gifts', 1000, 'misc',
  'f1000000-0000-0000-0000-000000000005', '2026-10-01');
select pg_temp.save('Gifts', 1000, 'misc',
  'f1000000-0000-0000-0000-000000000005', '2026-10-01');
select eq(pg_temp.plan('2026-10-01'), 'Gifts misc 1000', 'a past month');
select eq(
  (select removed from public.category_budgets
     where effective_month = '2026-11-01'),
  true, 'and it stays in its month');

reset role;
