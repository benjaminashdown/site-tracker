-- Foundation schema for the site tracker demo.
--
-- Rules this migration sets up:
--   * Row Level Security is on for every table.
--   * Signed in users can read sites, gate_checks, audit_log and their own profile.
--   * Anonymous users can read nothing.
--   * App users cannot insert, update or delete rows in any table directly.
--   * All changes go through 2 functions: set_gate_check and approve_gate.
--     Both write to audit_log, including refused attempts.

-- ---------------------------------------------------------------------------
-- Types
-- ---------------------------------------------------------------------------

create type public.app_role as enum ('planner', 'director');

-- The order of the values is the order of the stages.
create type public.site_stage as enum ('land', 'planning', 'technical', 'build');

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null default '',
  role public.app_role not null default 'planner',
  created_at timestamptz not null default now()
);

comment on table public.profiles is 'One row per user. Role can only be changed by an admin in the database.';

create table public.sites (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  area text not null,
  homes integer not null check (homes > 0),
  stage public.site_stage not null default 'land',
  created_at timestamptz not null default now()
);

create table public.gate_checks (
  id uuid primary key default gen_random_uuid(),
  site_id uuid not null references public.sites (id) on delete cascade,
  -- Build is the last stage, so it has no gate to approve.
  stage public.site_stage not null check (stage <> 'build'),
  label text not null,
  done boolean not null default false,
  done_by uuid references public.profiles (id) on delete set null,
  done_at timestamptz,
  unique (site_id, stage, label),
  -- An open check has no completion details.
  check (done or (done_by is null and done_at is null))
);

create index gate_checks_site_stage_idx on public.gate_checks (site_id, stage);

create table public.audit_log (
  id bigint generated always as identity primary key,
  -- Null only when an attempt named a site or check that does not exist.
  -- Restrict: a site with history cannot be deleted.
  site_id uuid references public.sites (id) on delete restrict,
  user_id uuid references public.profiles (id) on delete set null,
  -- Copied from the profile at the time of the action. Users can only read
  -- their own profile, so this is how the log shows who did something.
  user_name text not null,
  user_role public.app_role not null,
  action text not null,
  detail text not null,
  created_at timestamptz not null default now()
);

create index audit_log_site_idx on public.audit_log (site_id, created_at desc);

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.sites enable row level security;
alter table public.gate_checks enable row level security;
alter table public.audit_log enable row level security;

-- Read only policies. There are no insert, update or delete policies.
create policy "Users can read their own profile"
  on public.profiles for select
  to authenticated
  using (id = (select auth.uid()));

create policy "Signed in users can read sites"
  on public.sites for select
  to authenticated
  using (true);

create policy "Signed in users can read gate checks"
  on public.gate_checks for select
  to authenticated
  using (true);

create policy "Signed in users can read the audit log"
  on public.audit_log for select
  to authenticated
  using (true);

-- ---------------------------------------------------------------------------
-- Grants
--
-- Supabase grants broad table rights to anon and authenticated by default.
-- Remove them all, then grant only what the app needs.
-- ---------------------------------------------------------------------------

revoke all on table public.profiles, public.sites, public.gate_checks, public.audit_log
  from public, anon, authenticated;

revoke all on all sequences in schema public from public, anon, authenticated;

grant usage on schema public to authenticated;

grant select on table public.profiles, public.sites, public.gate_checks, public.audit_log
  to authenticated;

-- Stop future tables, sequences and functions in public being exposed
-- automatically. Each new object must be granted explicitly.
-- Postgres lets PUBLIC run every new function unless this is revoked for the
-- whole database; "in schema" alone cannot remove that built in right.
alter default privileges revoke execute on functions from public;
alter default privileges in schema public
  revoke all on tables from public, anon, authenticated;
alter default privileges in schema public
  revoke all on sequences from public, anon, authenticated;
alter default privileges in schema public
  revoke all on functions from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- New user trigger: create a profile for every new auth user.
-- Role is never taken from user input; it always starts as planner.
-- ---------------------------------------------------------------------------

create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''));
  return new;
end;
$$;

revoke all on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- set_gate_check: tick or untick a check on a site's current stage.
-- Planners and directors can both use it.
-- Returns {"ok": true|false, "message": "..."}. Refusals are logged, not raised.
-- ---------------------------------------------------------------------------

create function public.set_gate_check(p_check_id uuid, p_done boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_check public.gate_checks%rowtype;
  v_site public.sites%rowtype;
  v_message text;
begin
  select * into v_profile from public.profiles where id = v_user_id;

  if v_user_id is null or v_profile.id is null then
    -- Cannot be logged against a user. Only reachable with a broken session.
    return jsonb_build_object('ok', false, 'message', 'You need to be signed in.');
  end if;

  select * into v_check from public.gate_checks where id = p_check_id for update;

  if not found then
    v_message := 'Check not found.';
    insert into public.audit_log (site_id, user_id, user_name, user_role, action, detail)
    values (null, v_user_id, v_profile.full_name, v_profile.role, 'set_gate_check_refused', v_message);
    return jsonb_build_object('ok', false, 'message', v_message);
  end if;

  select * into v_site from public.sites where id = v_check.site_id for update;

  if v_check.stage <> v_site.stage then
    v_message := format(
      'Refused: "%s" belongs to the %s stage but the site is in %s.',
      v_check.label, v_check.stage, v_site.stage
    );
    insert into public.audit_log (site_id, user_id, user_name, user_role, action, detail)
    values (v_site.id, v_user_id, v_profile.full_name, v_profile.role, 'set_gate_check_refused', v_message);
    return jsonb_build_object('ok', false, 'message', v_message);
  end if;

  update public.gate_checks
  set done = p_done,
      done_by = case when p_done then v_user_id end,
      done_at = case when p_done then now() end
  where id = v_check.id;

  v_message := format(
    '"%s" marked as %s.',
    v_check.label, case when p_done then 'done' else 'not done' end
  );
  insert into public.audit_log (site_id, user_id, user_name, user_role, action, detail)
  values (v_site.id, v_user_id, v_profile.full_name, v_profile.role, 'set_gate_check', v_message);

  return jsonb_build_object('ok', true, 'message', v_message);
end;
$$;

-- ---------------------------------------------------------------------------
-- approve_gate: move a site to its next stage.
-- Refuses if the user is not a director, the site is already in Build,
-- the current stage has no checks, or any check is incomplete.
-- Returns {"ok": true|false, "message": "...", "stage": "..."}.
-- Refusals are logged, not raised.
-- ---------------------------------------------------------------------------

create function public.approve_gate(p_site_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_site public.sites%rowtype;
  v_total integer;
  v_open integer;
  v_next public.site_stage;
  v_message text;
begin
  select * into v_profile from public.profiles where id = v_user_id;

  if v_user_id is null or v_profile.id is null then
    -- Cannot be logged against a user. Only reachable with a broken session.
    return jsonb_build_object('ok', false, 'message', 'You need to be signed in.');
  end if;

  select * into v_site from public.sites where id = p_site_id for update;

  if not found then
    v_message := 'Site not found.';
    insert into public.audit_log (site_id, user_id, user_name, user_role, action, detail)
    values (null, v_user_id, v_profile.full_name, v_profile.role, 'approve_gate_refused', v_message);
    return jsonb_build_object('ok', false, 'message', v_message);
  end if;

  if v_profile.role <> 'director' then
    v_message := 'Refused: only a director can approve a gate.';
  elsif v_site.stage = 'build' then
    v_message := 'Refused: the site is already in Build.';
  else
    select count(*), count(*) filter (where not done)
    into v_total, v_open
    from public.gate_checks
    where site_id = v_site.id and stage = v_site.stage;

    if v_total = 0 then
      v_message := format('Refused: the %s stage has no checks.', v_site.stage);
    elsif v_open > 0 then
      v_message := format(
        'Refused: %s of %s checks for the %s stage are not done.',
        v_open, v_total, v_site.stage
      );
    end if;
  end if;

  if v_message is not null then
    insert into public.audit_log (site_id, user_id, user_name, user_role, action, detail)
    values (v_site.id, v_user_id, v_profile.full_name, v_profile.role, 'approve_gate_refused', v_message);
    return jsonb_build_object('ok', false, 'message', v_message, 'stage', v_site.stage);
  end if;

  -- enum_range(x, null) lists x and every later value, so [2] is the next stage.
  v_next := (enum_range(v_site.stage, null::public.site_stage))[2];

  update public.sites set stage = v_next where id = v_site.id;

  v_message := format('Gate approved: %s moved to %s.', v_site.stage, v_next);
  insert into public.audit_log (site_id, user_id, user_name, user_role, action, detail)
  values (v_site.id, v_user_id, v_profile.full_name, v_profile.role, 'approve_gate', v_message);

  return jsonb_build_object('ok', true, 'message', v_message, 'stage', v_next);
end;
$$;

-- Only signed in users can run the 2 functions.
revoke all on function public.set_gate_check(uuid, boolean) from public, anon, authenticated;
revoke all on function public.approve_gate(uuid) from public, anon, authenticated;
grant execute on function public.set_gate_check(uuid, boolean) to authenticated;
grant execute on function public.approve_gate(uuid) to authenticated;
