create or replace function private.notify_direct_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_recipient uuid;
  v_sender_name text;
  v_preview text;
begin
  select cm.user_id into v_recipient
  from public.conversation_members cm
  where cm.conversation_id = new.conversation_id
    and cm.user_id <> new.sender_id
  limit 1;
  if v_recipient is null then return new; end if;
  select coalesce(p.display_name, 'یک بازیکن') into v_sender_name
  from public.profiles p where p.user_id = new.sender_id;
  v_preview := case
    when new.message_type = 'image' then 'یک تصویر فرستاد.'
    when new.message_type = 'sticker' then 'یک استیکر فرستاد.'
    else left(new.body, 120)
  end;
  insert into public.notifications (user_id, notification_type, title_fa, body_fa, payload)
  values (
    v_recipient, 'direct_message', coalesce(v_sender_name, 'پیام جدید'),
    v_preview,
    jsonb_build_object('conversation_id', new.conversation_id, 'message_id', new.id)
  );
  return new;
end;
$function$;
revoke all on function private.notify_direct_message() from public;
revoke all on function private.notify_direct_message() from anon;
revoke all on function private.notify_direct_message() from authenticated;
drop trigger if exists notify_direct_message_after_insert on public.messages;
create trigger notify_direct_message_after_insert
after insert on public.messages
for each row
when (new.message_type <> 'system')
execute function private.notify_direct_message();
grant update (is_read) on public.notifications to authenticated;
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'notifications'
  ) then
    alter publication supabase_realtime add table public.notifications;
  end if;
end
$$;
