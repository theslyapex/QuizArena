drop policy if exists "members can send messages as themselves" on public.messages;

create policy "members can send messages as themselves"
on public.messages
for insert to authenticated
with check (
  sender_id = (select auth.uid())
  and exists (
    select 1 from public.conversation_members cm
    where cm.conversation_id = messages.conversation_id
      and cm.user_id = (select auth.uid())
  )
  and exists (
    select 1 from public.conversations c
    where c.id = messages.conversation_id
      and (
        c.kind = 'group'
        or exists (
          select 1
          from public.conversation_members other_member
          join public.friendships f
            on f.user_low = least((select auth.uid()), other_member.user_id)
           and f.user_high = greatest((select auth.uid()), other_member.user_id)
           and f.status = 'accepted'
          where other_member.conversation_id = messages.conversation_id
            and other_member.user_id <> (select auth.uid())
        )
      )
  )
);
