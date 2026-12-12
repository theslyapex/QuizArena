create or replace function public.get_my_badges()
returns jsonb language sql security definer set search_path=''
as $$ select private.get_my_badges(); $$;
revoke all on function public.get_my_badges() from public,anon;
grant execute on function public.get_my_badges() to authenticated;
