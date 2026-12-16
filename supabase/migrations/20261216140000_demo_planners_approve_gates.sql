-- Deliberate mistake for a demo. Do not merge.
--
-- Replaces public.approve_gate without the check that the user is a director,
-- so any signed in user can approve a gate. Everything else is unchanged.

create or replace function public.approve_gate(p_site_id uuid)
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

  if v_site.stage = 'build' then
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

revoke all on function public.approve_gate(uuid) from public, anon, authenticated;
grant execute on function public.approve_gate(uuid) to authenticated;
