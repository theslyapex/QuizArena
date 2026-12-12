-- Fix authenticated RPC wrappers that delegate to private SECURITY DEFINER helpers.
-- The public wrappers remain the only Data API entry points; anonymous access stays revoked.
create or replace function public.get_missions_overview()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  return private.get_missions_overview();
end;
$function$;

create or replace function public.get_progression_overview()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  return private.get_progression_overview();
end;
$function$;

revoke all on function public.get_missions_overview() from public, anon;
revoke all on function public.get_progression_overview() from public, anon;
grant execute on function public.get_missions_overview() to authenticated;
grant execute on function public.get_progression_overview() to authenticated;
