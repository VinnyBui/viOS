-- One-off: load the owner's budget sheet ("Budget II") as the plan from
-- October 2026. Run once against the hosted project after finance_core.
-- Sign-ups are disabled, so the only user is the owner. Does nothing if
-- there is no user or the owner already has categories.
do $$
declare
  owner uuid;
  cat uuid;
  row record;
begin
  select id into owner from auth.users order by created_at limit 1;
  if owner is null
     or exists (select 1 from public.categories where user_id = owner) then
    return;
  end if;

  for row in
    select * from (values
      ('income'::public.budget_group,   'Paychecks',     'pay',      1, 200000, null::smallint),
      ('income',   'OT',            'pay',      2,      0, null),
      ('savings',  'Roth IRA',      'savings',  1,  20000, null),
      ('savings',  'Investment',    'savings',  2,      0, null),
      ('bills',    'Claude',        'bill',     1,   2000, 1),
      ('bills',    'Apple',         'bill',     2,    299, 4),
      ('bills',    'Car Insurance', 'bill',     3,  26227, 11),
      ('bills',    'Car Payment',   'bill',     4,  50000, 11),
      ('expenses', 'Charging',      'charging', 1,  12000, null),
      ('expenses', 'Eat Out',       'food',     2,  30000, null),
      ('expenses', 'Personal Care', 'care',     3,  15000, null),
      ('expenses', 'Shopping',      'shopping', 4,  15000, null),
      ('expenses', 'Misc',          'misc',     5,   5000, null),
      ('debt',     'Discover Loan', 'loan',     1,  18000, 6),
      ('debt',     'Student Loan',  'loan',     2,   6000, 17)
    ) as t(grp, name, icon, sort_order, amount_cents, due_day)
  loop
    insert into public.categories (user_id, "group", name, icon, sort_order)
    values (owner, row.grp, row.name, row.icon, row.sort_order)
    returning id into cat;

    insert into public.category_budgets
      (category_id, user_id, effective_month, amount_cents, due_day)
    values (cat, owner, date '2026-10-01', row.amount_cents, row.due_day);
  end loop;
end $$;
