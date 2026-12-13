create or replace function private.notify_clan_chat_message()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_clan_name text; v_sender_name text; v_avatar text; v_member record;
begin
 if new.message_type='system_event' or new.deleted_at is not null or coalesce(new.body,'')='' then return new; end if;
 select c.name into v_clan_name from private.clans c where c.id=new.clan_id;
 select coalesce(p.display_name,'عضو کلن'),p.avatar_path into v_sender_name,v_avatar
 from public.profiles p where p.user_id=new.sender_id;
 for v_member in select m.user_id from private.clan_members m
 where m.clan_id=new.clan_id and m.left_at is null and m.user_id<>new.sender_id
 loop
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  values(v_member.user_id,'clan_message','پیام از کلن '||coalesce(v_clan_name,'شما'),
    'توسط '||coalesce(v_sender_name,'عضو کلن')||': '||left(new.body,90),
    jsonb_build_object('clan_id',new.clan_id,'clan_name',v_clan_name,'sender_user_id',new.sender_id,
      'sender_name',v_sender_name,'sender_avatar_path',v_avatar,'message_id',new.id));
 end loop;
 return new;
end $$;