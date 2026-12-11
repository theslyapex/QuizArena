create or replace function public.open_direct_conversation(p_other_user uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_me uuid := auth.uid();
  v_conversation_id uuid;
begin
  if v_me is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_other_user is null or p_other_user = v_me then
    raise exception 'Invalid recipient' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and f.user_low = least(v_me, p_other_user)
      and f.user_high = greatest(v_me, p_other_user)
  ) then
    raise exception 'You can only chat with accepted friends' using errcode = '42501';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      least(v_me::text, p_other_user::text) || ':' ||
      greatest(v_me::text, p_other_user::text), 0
    )
  );

  select c.id into v_conversation_id
  from public.conversations c
  where c.kind = 'direct'
    and exists (
      select 1 from public.conversation_members cm
      where cm.conversation_id = c.id and cm.user_id = v_me
    )
    and exists (
      select 1 from public.conversation_members cm
      where cm.conversation_id = c.id and cm.user_id = p_other_user
    )
    and (
      select count(*) from public.conversation_members cm
      where cm.conversation_id = c.id
    ) = 2
  limit 1;

  if v_conversation_id is null then
    insert into public.conversations (kind, created_by)
    values ('direct', v_me)
    returning id into v_conversation_id;

    insert into public.conversation_members (conversation_id, user_id)
    values (v_conversation_id, v_me), (v_conversation_id, p_other_user);
  end if;
  return v_conversation_id;
end;
$function$;

revoke all on function public.open_direct_conversation(uuid) from public;
revoke all on function public.open_direct_conversation(uuid) from anon;
grant execute on function public.open_direct_conversation(uuid) to authenticated;

create policy "members can update their own read cursor"
on public.conversation_members
for update to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

grant update (last_read_at) on public.conversation_members to authenticated;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'messages'
  ) then
    alter publication supabase_realtime add table public.messages;
  end if;
end
$$;
