insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat-attachments', 'chat-attachments', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create policy "conversation members can view chat attachments"
on storage.objects for select to authenticated
using (
  bucket_id = 'chat-attachments'
  and private.is_conversation_member((storage.foldername(name))[1]::uuid)
);

create policy "conversation members can upload their own chat attachments"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'chat-attachments'
  and private.is_conversation_member((storage.foldername(name))[1]::uuid)
  and (storage.foldername(name))[2] = (select auth.uid())::text
);

create policy "uploaders can delete their own chat attachments"
on storage.objects for delete to authenticated
using (
  bucket_id = 'chat-attachments'
  and private.is_conversation_member((storage.foldername(name))[1]::uuid)
  and (storage.foldername(name))[2] = (select auth.uid())::text
);

alter table public.messages
drop constraint if exists messages_message_type_check;
alter table public.messages
add constraint messages_message_type_check
check (message_type = any (array['text'::text, 'sticker'::text, 'image'::text, 'system'::text]));
