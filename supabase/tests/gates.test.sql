-- Database tests for gates, roles, Row Level Security and the audit log.
-- Run with: supabase test db
-- Everything runs in one transaction and is rolled back at the end.

begin;

create extension if not exists pgtap with schema extensions;

select plan(50);

-- ---------------------------------------------------------------------------
-- Setup, as the database owner
-- ---------------------------------------------------------------------------

insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'planner@example.test', '{"full_name": "Test Planner"}'),
  ('22222222-2222-2222-2222-222222222222', 'director@example.test', '{"full_name": "Test Director"}');

select is(
  (select count(*)::int from public.profiles
   where id in ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222')),
  2,
  'A profile is created automatically for each new user'
);

select is(
  (select role from public.profiles where id = '11111111-1111-1111-1111-111111111111'),
  'planner'::public.app_role,
  'New users start as planners'
);

select is(
  (select full_name from public.profiles where id = '11111111-1111-1111-1111-111111111111'),
  'Test Planner',
  'The full name is copied to the profile'
);

update public.profiles set role = 'director' where id = '22222222-2222-2222-2222-222222222222';

insert into public.sites (id, name, area, homes, stage) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'Test Site One', 'Test Area', 10, 'land'),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'Test Site Two', 'Test Area', 10, 'build');

insert into public.gate_checks (id, site_id, stage, label) values
  ('bbbbbbbb-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', 'land', 'First land check'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000001', 'land', 'Second land check'),
  ('bbbbbbbb-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000001', 'technical', 'Later check');

-- ---------------------------------------------------------------------------
-- A planner cannot approve a gate
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);

select is(
  (public.approve_gate('aaaaaaaa-0000-0000-0000-000000000001') ->> 'ok')::boolean,
  false,
  'A planner cannot approve a gate'
);

select is(
  (select stage from public.sites where id = 'aaaaaaaa-0000-0000-0000-000000000001'),
  'land'::public.site_stage,
  'The site stays in Land after a planner tries to approve'
);

-- ---------------------------------------------------------------------------
-- A director cannot approve while checks are incomplete
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub": "22222222-2222-2222-2222-222222222222", "role": "authenticated"}', true);

select public.approve_gate('aaaaaaaa-0000-0000-0000-000000000001') as director_open_checks \gset

select is(
  (:'director_open_checks'::jsonb ->> 'ok')::boolean,
  false,
  'A director cannot approve a gate with incomplete checks'
);

select is(
  :'director_open_checks'::jsonb ->> 'message',
  'Refused: 2 of 2 checks for the land stage are not done.',
  'A director is refused because the checks are not done'
);

select is(
  (select stage from public.sites where id = 'aaaaaaaa-0000-0000-0000-000000000001'),
  'land'::public.site_stage,
  'The site stays in Land when checks are incomplete'
);

-- ---------------------------------------------------------------------------
-- Refusals are logged
-- ---------------------------------------------------------------------------

reset role;

select is(
  (select count(*)::int from public.audit_log
   where action = 'approve_gate_refused'
     and site_id = 'aaaaaaaa-0000-0000-0000-000000000001'
     and user_id = '11111111-1111-1111-1111-111111111111'),
  1,
  'The planner''s refused approval is in the audit log'
);

select results_eq(
  $$ select user_name, user_role from public.audit_log
     where action = 'approve_gate_refused'
       and user_id = '11111111-1111-1111-1111-111111111111' $$,
  $$ values ('Test Planner', 'planner'::public.app_role) $$,
  'A refusal records the user''s name and role at the time'
);

select is(
  (select count(*)::int from public.audit_log
   where action = 'approve_gate_refused'
     and site_id = 'aaaaaaaa-0000-0000-0000-000000000001'
     and user_id = '22222222-2222-2222-2222-222222222222'
     and detail like '%not done%'),
  1,
  'The director''s refused approval is in the audit log with the reason'
);

-- ---------------------------------------------------------------------------
-- set_gate_check
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);

select is(
  (public.set_gate_check('bbbbbbbb-0000-0000-0000-000000000001', true) ->> 'ok')::boolean,
  true,
  'A planner can tick a check on the current stage'
);

select public.set_gate_check('bbbbbbbb-0000-0000-0000-000000000003', true) as wrong_stage_check \gset

select is(
  (:'wrong_stage_check'::jsonb ->> 'ok')::boolean,
  false,
  'A check for a different stage is refused'
);

select is(
  :'wrong_stage_check'::jsonb ->> 'message',
  'Refused: "Later check" belongs to the technical stage but the site is in land.',
  'A check for a different stage is refused because of the stage'
);

select is(
  (select done from public.gate_checks where id = 'bbbbbbbb-0000-0000-0000-000000000003'),
  false,
  'The other stage''s check is unchanged'
);

select is(
  (public.set_gate_check('bbbbbbbb-0000-0000-0000-000000000002', true) ->> 'ok')::boolean,
  true,
  'A planner can tick the second check'
);

reset role;

select is(
  (select done_by from public.gate_checks where id = 'bbbbbbbb-0000-0000-0000-000000000001'),
  '11111111-1111-1111-1111-111111111111'::uuid,
  'The check records who ticked it'
);

select is(
  (select count(*)::int from public.audit_log
   where site_id = 'aaaaaaaa-0000-0000-0000-000000000001'
     and action in ('set_gate_check', 'set_gate_check_refused')),
  3,
  'Every set_gate_check call is in the audit log, including the refusal'
);

-- ---------------------------------------------------------------------------
-- A planner cannot approve a gate, even when every check is done
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);

select is(
  public.approve_gate('aaaaaaaa-0000-0000-0000-000000000001') ->> 'message',
  'Refused: only a director can approve a gate.',
  'A planner cannot approve a gate when every check is done, because they are not a director'
);

select is(
  (select stage from public.sites where id = 'aaaaaaaa-0000-0000-0000-000000000001'),
  'land'::public.site_stage,
  'The site stays in Land after a planner tries to approve with every check done'
);

reset role;

-- ---------------------------------------------------------------------------
-- A director can approve when every check is done
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub": "22222222-2222-2222-2222-222222222222", "role": "authenticated"}', true);

select is(
  public.approve_gate('aaaaaaaa-0000-0000-0000-000000000001') ->> 'stage',
  'planning',
  'A director can approve a gate when every check is done'
);

select is(
  (select stage from public.sites where id = 'aaaaaaaa-0000-0000-0000-000000000001'),
  'planning'::public.site_stage,
  'The site moves to Planning'
);

select public.approve_gate('aaaaaaaa-0000-0000-0000-000000000001') as director_no_checks \gset

select is(
  (:'director_no_checks'::jsonb ->> 'ok')::boolean,
  false,
  'A director cannot approve a stage that has no checks'
);

select is(
  :'director_no_checks'::jsonb ->> 'message',
  'Refused: the planning stage has no checks.',
  'A director is refused because the stage has no checks'
);

select public.approve_gate('aaaaaaaa-0000-0000-0000-000000000002') as director_in_build \gset

select is(
  (:'director_in_build'::jsonb ->> 'ok')::boolean,
  false,
  'A director cannot approve a site that is already in Build'
);

select is(
  :'director_in_build'::jsonb ->> 'message',
  'Refused: the site is already in Build.',
  'A director is refused because the site is already in Build'
);

reset role;

select is(
  (select count(*)::int from public.audit_log
   where action = 'approve_gate'
     and site_id = 'aaaaaaaa-0000-0000-0000-000000000001'
     and user_id = '22222222-2222-2222-2222-222222222222'),
  1,
  'The approval is in the audit log'
);

select results_eq(
  $$ select user_name, user_role from public.audit_log
     where action = 'approve_gate'
       and site_id = 'aaaaaaaa-0000-0000-0000-000000000001' $$,
  $$ values ('Test Director', 'director'::public.app_role) $$,
  'An approval records the user''s name and role at the time'
);

select is(
  (select count(*)::int from public.audit_log
   where site_id = 'aaaaaaaa-0000-0000-0000-000000000001'
     and (user_name is null or user_role is null)),
  0,
  'Every audit entry has a user name and role'
);

select throws_ok(
  $$ delete from public.sites where id = 'aaaaaaaa-0000-0000-0000-000000000001' $$,
  '23503', null,
  'A site with audit history cannot be deleted'
);

-- ---------------------------------------------------------------------------
-- Nobody can edit the audit log, their own role or any table directly
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub": "22222222-2222-2222-2222-222222222222", "role": "authenticated"}', true);

select throws_ok(
  $$ update public.audit_log set detail = 'changed' $$,
  '42501', null,
  'A signed in user cannot update the audit log'
);

select throws_ok(
  $$ delete from public.audit_log $$,
  '42501', null,
  'A signed in user cannot delete from the audit log'
);

select throws_ok(
  $$ insert into public.audit_log (action, detail) values ('fake', 'fake') $$,
  '42501', null,
  'A signed in user cannot add to the audit log'
);

select throws_ok(
  $$ update public.profiles set role = 'planner' where id = '22222222-2222-2222-2222-222222222222' $$,
  '42501', null,
  'A director cannot change their own role'
);

select set_config('request.jwt.claims', '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);

select throws_ok(
  $$ update public.profiles set role = 'director' where id = '11111111-1111-1111-1111-111111111111' $$,
  '42501', null,
  'A planner cannot change their own role'
);

select throws_ok(
  $$ update public.sites set stage = 'build' $$,
  '42501', null,
  'A signed in user cannot change a site directly'
);

select throws_ok(
  $$ update public.gate_checks set done = true $$,
  '42501', null,
  'A signed in user cannot change a gate check directly'
);

select is(
  (select count(*)::int from public.profiles),
  1,
  'A signed in user can read only their own profile'
);

select ok(
  (select count(*) from public.sites) > 0
    and (select count(*) from public.gate_checks) > 0
    and (select count(*) from public.audit_log) > 0,
  'A signed in user can read sites, gate checks and the audit log'
);

-- ---------------------------------------------------------------------------
-- Anonymous users can read nothing and run nothing
-- ---------------------------------------------------------------------------

reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role": "anon"}', true);

select throws_ok($$ select * from public.sites $$, '42501', null, 'Anonymous users cannot read sites');
select throws_ok($$ select * from public.gate_checks $$, '42501', null, 'Anonymous users cannot read gate checks');
select throws_ok($$ select * from public.audit_log $$, '42501', null, 'Anonymous users cannot read the audit log');
select throws_ok($$ select * from public.profiles $$, '42501', null, 'Anonymous users cannot read profiles');
select throws_ok(
  $$ select public.approve_gate('aaaaaaaa-0000-0000-0000-000000000001') $$,
  '42501', null,
  'Anonymous users cannot run approve_gate'
);
select throws_ok(
  $$ select public.set_gate_check('bbbbbbbb-0000-0000-0000-000000000001', false) $$,
  '42501', null,
  'Anonymous users cannot run set_gate_check'
);

-- ---------------------------------------------------------------------------
-- Each function's search_path is locked
-- ---------------------------------------------------------------------------

reset role;

select is(
  (select count(*)::int from pg_proc
   where pronamespace = 'public'::regnamespace
     and proname in ('set_gate_check', 'approve_gate', 'handle_new_user')
     and 'search_path=""' = any (proconfig)),
  3,
  'Every function has a locked search_path'
);

-- ---------------------------------------------------------------------------
-- Guard: app users can run only the 2 gate functions in public
-- ---------------------------------------------------------------------------

select is_empty(
  $$ select p.oid::regprocedure::text from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and has_function_privilege('anon', p.oid, 'execute') $$,
  'Anonymous users cannot run any function in public'
);

select set_eq(
  $$ select p.proname::text from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and has_function_privilege('authenticated', p.oid, 'execute') $$,
  array['set_gate_check', 'approve_gate'],
  'Signed in users can run only set_gate_check and approve_gate in public'
);

-- ---------------------------------------------------------------------------
-- A new function is not runnable by app users until it is granted
-- ---------------------------------------------------------------------------

create function public.throwaway_test_function()
returns integer
language sql
as $$ select 1 $$;

set local role anon;
select throws_ok(
  $$ select public.throwaway_test_function() $$,
  '42501', null,
  'Anonymous users cannot run a new function that has not been granted'
);

reset role;
set local role authenticated;
select throws_ok(
  $$ select public.throwaway_test_function() $$,
  '42501', null,
  'Signed in users cannot run a new function that has not been granted'
);

reset role;

select * from finish();

rollback;
