# Sourced by run.sh: 30 scans at once record exactly the day's 20.
run -c "insert into auth.users values ('00000000-0000-0000-0000-0000000000ee')"
for _ in $(seq 30); do
  run -c "begin; set local role authenticated;
    set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ee';
    select public.scan_begin(); select pg_sleep(0.05); commit;" >/dev/null &
done
wait
n=$(psql -X -At -d "$db" -c "select count(*) from public.scan_usage
  where user_id = '00000000-0000-0000-0000-0000000000ee'")
[ "$n" = 20 ] || { echo "FAIL: $n scans recorded, limit 20"; exit 1; }
