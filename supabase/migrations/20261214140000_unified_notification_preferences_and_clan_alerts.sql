create table if not exists public.user_notification_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  settings jsonb not null default '{"direct_messages":true,"clan_messages":true,"friend_requests":true,"game_requests":true,"clan_events":true,"rewards":true,"system":true}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table public.user_notification_preferences enable row level security;
drop policy if exists "Users read own notification preferences" on public.user_notification_preferences;
create policy "Users read own notification preferences" on public.user_notification_preferences for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists "Users insert own notification preferences" on public.user_notification_preferences;
create policy "Users insert own notification preferences" on public.user_notification_preferences for insert to authenticated with check ((select auth.uid())=user_id);
drop policy if exists "Users update own notification preferences" on public.user_notification_preferences;
create policy "Users update own notification preferences" on public.user_notification_preferences for update to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
grant select,insert,update on public.user_notification_preferences to authenticated;

create or replace function private.filter_disabled_notification()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_category text; v_enabled boolean;
begin
 v_category := case
  when new.notification_type in ('direct_message','duel_social_message') then 'direct_messages'
  when new.notification_type in ('clan_message') then 'clan_messages'
  when new.notification_type in ('friend_request','friend_request_received') then 'friend_requests'
  when new.notification_type in ('match_invitation','clan_async_challenge','clan_challenge_received','clan_team_match_invitation','battle_room_invitation') then 'game_requests'
  when new.notification_type like 'clan_%' then 'clan_events'
  when new.notification_type in ('mission_reward','daily_login_reward','level_up','season_reward') then 'rewards'
  else 'system' end;
 select coalesce((settings->>v_category)::boolean,true) into v_enabled from public.user_notification_preferences where user_id=new.user_id;
 if coalesce(v_enabled,true)=false then return null; end if;
 return new;
end $$;
drop trigger if exists filter_disabled_notification_before_insert on public.notifications;
create trigger filter_disabled_notification_before_insert before insert on public.notifications for each row execute function private.filter_disabled_notification();

create or replace function private.notify_direct_message()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_recipient uuid; v_sender_name text; v_preview text; v_avatar text;
begin
 select cm.user_id into v_recipient from public.conversation_members cm where cm.conversation_id=new.conversation_id and cm.user_id<>new.sender_id limit 1;
 if v_recipient is null then return new; end if;
 select coalesce(p.display_name,'یک بازیکن'),p.avatar_path into v_sender_name,v_avatar from public.profiles p where p.user_id=new.sender_id;
 v_preview:=case when new.message_type='image' then 'یک تصویر فرستاد.' when new.message_type='sticker' then 'یک استیکر فرستاد.' else left(new.body,120) end;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 values(v_recipient,'direct_message',coalesce(v_sender_name,'پیام جدید'),v_preview,
 jsonb_build_object('conversation_id',new.conversation_id,'message_id',new.id,'sender_user_id',new.sender_id,'sender_avatar_path',v_avatar));
 return new;
end $$;

create or replace function private.notify_clan_chat_message()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_clan_name text; v_sender_name text; v_avatar text; v_member record;
begin
 if new.message_type='system_event' or new.deleted_at is not null or coalesce(new.body,'')='' then return new; end if;
 select c.name into v_clan_name from private.clans c where c.id=new.clan_id;
 select coalesce(p.display_name,'عضو کلن'),p.avatar_path into v_sender_name,v_avatar from public.profiles p where p.user_id=new.sender_id;
 for v_member in select m.user_id from private.clan_members m where m.clan_id=new.clan_id and m.left_at is null and m.user_id<>new.sender_id loop
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  values(v_member.user_id,'clan_message','پیام از کلن '||coalesce(v_clan_name,'شما'),
    'توسط '||coalesce(v_sender_name,'عضو کلن')||': '||left(new.body,90),
    jsonb_build_object('clan_id',new.clan_id,'clan_name',v_clan_name,'sender_user_id',new.sender_id,'sender_avatar_path',v_avatar,'message_id',new.id));
 end loop;
 return new;
end $$;
drop trigger if exists notify_clan_chat_message_after_insert on public.clan_messages;
create trigger notify_clan_chat_message_after_insert after insert on public.clan_messages for each row execute function private.notify_clan_chat_message();
