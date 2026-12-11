-- Let either participant remove a friendship or dismiss a pending request.
create policy "participants can remove friendships"
on public.friendships
for delete
to authenticated
using (
  (select auth.uid()) = user_low
  or (select auth.uid()) = user_high
);

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'friendships'
  ) then
    alter publication supabase_realtime add table public.friendships;
  end if;
end
$$;
