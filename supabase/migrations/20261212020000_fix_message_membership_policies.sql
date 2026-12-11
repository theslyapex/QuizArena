-- Correct message membership checks. The old policy compared the membership
-- row's conversation_id to itself, which is always true.
drop policy if exists "conversation members can read messages" on public.messages;
create policy "conversation members can read messages"
on public.messages
for select
to authenticated
using (
  exists (
    select 1
    from public.conversation_members cm
    where cm.conversation_id = messages.conversation_id
      and cm.user_id = (select auth.uid())
  )
);

drop policy if exists "members can send messages as themselves" on public.messages;
create policy "members can send messages as themselves"
on public.messages
for insert
to authenticated
with check (
  sender_id = (select auth.uid())
  and exists (
    select 1
    from public.conversation_members cm
    where cm.conversation_id = messages.conversation_id
      and cm.user_id = (select auth.uid())
  )
);
