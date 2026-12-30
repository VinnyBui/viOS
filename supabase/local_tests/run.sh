#!/usr/bin/env bash
# Applies every migration to a throwaway Postgres and runs the SQL tests.
# Needs Postgres 16+ with pgvector. Run as a user that can use psql:
#   PGHOST=... PGPORT=... bash supabase/local_tests/run.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
db=vios_ask_test
dropdb --if-exists "$db"
createdb "$db"
run() { psql -X -q -v ON_ERROR_STOP=1 -d "$db" "$@"; }
run -f "$here/shim.sql"
# Some migrations expect objects only Supabase has; skip that one.
for f in "$here"/../migrations/*.sql; do
  case "$f" in *lock_rls_auto_enable*) continue ;; esac
  run -f "$f"
done
# ask_test.sql sorts first and defines eq for the others.
for f in "$here"/*_test.sql; do
  run -f "$f"
done
run -c "insert into auth.users values ('00000000-0000-0000-0000-0000000000cc');
  insert into public.ask_access (user_id, enabled, daily_limit)
  values ('00000000-0000-0000-0000-0000000000cc', true, 5);"
for _ in $(seq 20); do
  run -c "begin; set local role authenticated;
    set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000cc';
    select public.ask_begin(); select pg_sleep(0.05); commit;" >/dev/null &
done
wait
n=$(psql -X -At -d "$db" -c "select count(*) from public.ask_usage
  where user_id = '00000000-0000-0000-0000-0000000000cc'")
[ "$n" = 5 ] || { echo "FAIL: $n questions recorded, limit 5"; exit 1; }
for f in "$here"/*_parallel.sh; do
  [ -e "$f" ] || continue
  . "$f"
done
dropdb "$db"
echo "database tests passed"
