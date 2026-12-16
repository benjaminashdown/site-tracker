#!/usr/bin/env bash
# Checks that supabase/reset-demo.sql puts the demo data back to a fresh seed,
# clears the audit log and leaves users and profiles alone.
# Run against a freshly seeded local database (supabase db start or db reset).
set -euo pipefail
cd "$(dirname "$0")/.."

DB_CONTAINER="${DB_CONTAINER:-supabase_db_site-tracker}"
TEST_USER="33333333-3333-3333-3333-333333333333"

psql_db() {
  docker exec -i "$DB_CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -qAt "$@"
}

demo_data() {
  psql_db <<'SQL'
select name, area, homes, stage from public.sites order by name;
select s.name, c.stage, c.label, c.done, c.done_by is null, (c.done_at is not null) = c.done
from public.gate_checks c join public.sites s on s.id = c.site_id
order by s.name, c.stage, c.label;
select 'audit rows', count(*) from public.audit_log;
SQL
}

people() {
  psql_db -c "select u.id, u.email, p.full_name, p.role from auth.users u left join public.profiles p on p.id = u.id order by u.id;"
}

cleanup() {
  psql_db -c "delete from public.audit_log where user_id = '$TEST_USER'; delete from auth.users where id = '$TEST_USER';" >/dev/null || true
}
trap cleanup EXIT

fresh="$(demo_data)"

# A user who exists before the reset and must still exist after it.
psql_db <<SQL
insert into auth.users (id, email, raw_user_meta_data)
values ('$TEST_USER', 'reset-test@example.test', '{"full_name": "Reset Tester"}');
update public.profiles set role = 'director' where id = '$TEST_USER';
SQL
people_before="$(people)"

# Change the demo data through the functions and directly.
psql_db <<SQL
select set_config('request.jwt.claims', '{"sub": "$TEST_USER", "role": "authenticated"}', false);
select public.set_gate_check(c.id, true)
from public.gate_checks c join public.sites s on s.id = c.site_id
where s.name = 'Orchard Rise' and c.stage = 'land';
select public.approve_gate(id) from public.sites where name = 'Orchard Rise';
select public.approve_gate(id) from public.sites where name = 'Mill Lane';
update public.sites set homes = 1, area = 'Changed' where name = 'Station Yard';
delete from public.gate_checks
where label = 'Appraisal refreshed'
  and site_id = (select id from public.sites where name = 'Kestrel Fields');
insert into public.gate_checks (site_id, stage, label)
select id, 'technical', 'Extra check' from public.sites where name = 'Bramble Way';
SQL

if [ "$(demo_data)" = "$fresh" ]; then
  echo "FAIL: the data did not change before the reset, so the test proves nothing"
  exit 1
fi

psql_db < supabase/reset-demo.sql

if [ "$(demo_data)" != "$fresh" ]; then
  echo "FAIL: after reset-demo.sql the data does not match a fresh seed"
  diff <(echo "$fresh") <(demo_data) || true
  exit 1
fi

if [ "$(people)" != "$people_before" ]; then
  echo "FAIL: reset-demo.sql changed users or profiles"
  exit 1
fi

echo "PASS: reset-demo.sql restores the fresh seed, clears the audit log and keeps users and profiles"
