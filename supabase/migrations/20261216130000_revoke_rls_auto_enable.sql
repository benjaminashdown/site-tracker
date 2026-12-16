-- Hosted Supabase projects can have public.rls_auto_enable(), added by the
-- "Enable RLS on new tables automatically" option. It is not created by our
-- migrations, and by default anon and authenticated can run it, which the
-- security advisor flags. App users should only run set_gate_check and
-- approve_gate, so remove their access. The check lets this run cleanly in
-- local and CI databases, where the function does not exist.

do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end $$;
