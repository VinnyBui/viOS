# The same new category saved five times at once is made once. Sourced by
# run.sh.
run -c "insert into auth.users values ('00000000-0000-0000-0000-0000000000f3');"
for _ in $(seq 5); do
  run -c "begin; set local role authenticated;
    set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f3';
    select public.save_plan('2026-12-01', '[{\"id\":null,\"group\":\"expenses\",
      \"name\":\"Pets\",\"icon\":\"misc\",\"sort_order\":1,
      \"amount_cents\":5000}]', '2026-12-31');
    select pg_sleep(0.2); commit;" >/dev/null &
done
wait
n=$(psql -X -At -d "$db" -c "select count(*) from public.categories
  where user_id = '00000000-0000-0000-0000-0000000000f3'")
[ "$n" = 1 ] || { echo "FAIL: $n categories from one save sent 5 times"; exit 1; }
