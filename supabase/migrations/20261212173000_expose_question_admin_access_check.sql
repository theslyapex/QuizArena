create or replace function public.has_question_admin_access()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from private.question_admins a
    where a.user_id = auth.uid()
  );
$$;

revoke all on function public.has_question_admin_access() from public, anon;
grant execute on function public.has_question_admin_access() to authenticated;
