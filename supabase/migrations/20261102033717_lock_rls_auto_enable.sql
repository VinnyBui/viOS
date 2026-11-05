-- rls_auto_enable() is the body of the ensure_rls event trigger. Triggers
-- don't check EXECUTE when they fire, so nobody needs to call it over the
-- API.
revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
