-- Keep the public RPC wrappers SECURITY INVOKER.
-- Authenticated callers need EXECUTE on the private helpers they delegate to.
-- The private schema is not exposed through the Data API; helpers enforce auth.uid()
-- and return only the calling user's own data.
create or replace function public.get_missions_overview()
returns jsonb language sql security invoker set search_path = ''
as $function$
  select private.get_missions_overview();
$function$;

create or replace function public.get_progression_overview()
returns jsonb language sql security invoker set search_path = ''
as $function$
  select private.get_progression_overview();
$function$;

revoke all on function private.get_missions_overview() from public, anon;
revoke all on function private.get_progression_overview() from public, anon;
grant execute on function private.get_missions_overview() to authenticated;
grant execute on function private.get_progression_overview() to authenticated;

revoke all on function public.get_missions_overview() from public, anon;
revoke all on function public.get_progression_overview() from public, anon;
grant execute on function public.get_missions_overview() to authenticated;
grant execute on function public.get_progression_overview() to authenticated;
