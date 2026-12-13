alter table public.clan_messages
  add column if not exists message_type text not null default 'text',
  add column if not exists event_type text,
  add column if not exists event_payload jsonb not null default '{}'::jsonb;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.clan_messages'::regclass
      and conname='clan_messages_message_type_check'
  ) then
    alter table public.clan_messages
      add constraint clan_messages_message_type_check
      check (message_type in ('text','system_event'));
  end if;
end $$;

create or replace function public.get_clan_chat_messages(
  p_clan_id uuid,
  p_before timestamptz default null,
  p_limit integer default 60
)
returns jsonb language plpgsql security definer set search_path='' as $function$
declare v_user uuid:=auth.uid(); v_rows jsonb;
begin
  if v_user is null or not private.is_active_clan_member(p_clan_id,v_user) then
    raise exception 'Not an active clan member' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(x.item order by x.created_at asc),'[]'::jsonb) into v_rows
  from (
    select m.created_at,jsonb_build_object(
      'id',m.id,'clan_id',m.clan_id,'sender_id',m.sender_id,
      'body',case when m.deleted_at is null then m.body else '' end,
      'created_at',m.created_at,'edited_at',m.edited_at,'deleted_at',m.deleted_at,
      'reply_to_id',m.reply_to_id,'sender_name',coalesce(p.display_name,p.username,'بازیکن'),
      'sender_username',p.username,'avatar_path',p.avatar_path,
      'reply_body',case when rm.deleted_at is null then rm.body else 'پیام حذف شده است.' end,
      'message_type',m.message_type,'event_type',m.event_type,'event_payload',m.event_payload,
      'profile_frame_key',ce.profile_frame_key,'chat_effect_key',ce.chat_effect_key,
      'entrance_effect_key',ce.entrance_effect_key
    ) as item
    from public.clan_messages m
    join public.profiles p on p.user_id=m.sender_id
    left join public.clan_messages rm on rm.id=m.reply_to_id
    left join private.player_cosmetic_equipment ce on ce.user_id=m.sender_id
    where m.clan_id=p_clan_id and (p_before is null or m.created_at<p_before)
    order by m.created_at desc,m.id desc
    limit greatest(1,least(coalesce(p_limit,60),100))
  ) x;
  return v_rows;
end;
$function$;

create or replace function private.publish_clan_cosmetic_equipment_event()
returns trigger language plpgsql security definer set search_path='' as $function$
declare
  v_old jsonb:=case when tg_op='UPDATE' then to_jsonb(old) else '{}'::jsonb end;
  v_change record; v_clan_id uuid; v_title text; v_body text;
begin
  for v_change in
    select c.slot,c.new_key,c.old_key,coalesce(c.new_key,c.old_key) item_key,
      (c.new_key is not null) equipped
    from (values
      ('profile_frame',new.profile_frame_key,v_old->>'profile_frame_key'),
      ('chat_effect',new.chat_effect_key,v_old->>'chat_effect_key'),
      ('entrance_effect',new.entrance_effect_key,v_old->>'entrance_effect_key')
    ) c(slot,new_key,old_key)
    where c.new_key is distinct from c.old_key and coalesce(c.new_key,c.old_key) is not null
  loop
    select i.title_fa into v_title from private.game_shop_items i where i.item_key=v_change.item_key limit 1;
    v_title:=coalesce(v_title,v_change.item_key);
    v_body:=case
      when v_change.equipped and v_change.slot='profile_frame' then 'قاب پروفایل «'||v_title||'» را فعال کرد.'
      when v_change.equipped and v_change.slot='chat_effect' then 'جلوه اختصاصی چت «'||v_title||'» را فعال کرد.'
      when v_change.equipped and v_change.slot='entrance_effect' then 'افکت ورود «'||v_title||'» را فعال کرد.'
      when v_change.slot='profile_frame' then 'قاب پروفایل «'||v_title||'» را غیرفعال کرد.'
      when v_change.slot='chat_effect' then 'جلوه چت «'||v_title||'» را غیرفعال کرد.'
      else 'افکت ورود «'||v_title||'» را غیرفعال کرد.'
    end;
    for v_clan_id in select cm.clan_id from private.clan_members cm
      where cm.user_id=new.user_id and cm.left_at is null
    loop
      insert into public.clan_messages(clan_id,sender_id,body,message_type,event_type,event_payload)
      values(v_clan_id,new.user_id,v_body,'system_event',
        case when v_change.equipped then 'cosmetic_equipped' else 'cosmetic_unequipped' end,
        jsonb_build_object('slot',v_change.slot,'item_key',v_change.item_key,
          'item_title',v_title,'equipped',v_change.equipped));
    end loop;
  end loop;
  return new;
end;
$function$;

drop trigger if exists publish_clan_cosmetic_equipment_event on private.player_cosmetic_equipment;
create trigger publish_clan_cosmetic_equipment_event
after insert or update of profile_frame_key,chat_effect_key,entrance_effect_key
on private.player_cosmetic_equipment for each row
execute function private.publish_clan_cosmetic_equipment_event();

create or replace function private.publish_clan_team_match_opened_event()
returns trigger language plpgsql security definer set search_path='' as $function$
declare v_clan_id uuid; v_clan_a text; v_clan_b text; v_room_code text;
begin
  select c.name into v_clan_a from private.clans c where c.id=new.clan_a_id;
  select c.name into v_clan_b from private.clans c where c.id=new.clan_b_id;
  select m.room_code into v_room_code from public.matches m where m.id=new.match_id;
  for v_clan_id in select distinct x from unnest(array[new.clan_a_id,new.clan_b_id]) as t(x)
  loop
    insert into public.clan_messages(clan_id,sender_id,body,message_type,event_type,event_payload)
    values(v_clan_id,new.created_by,
      'اتاق نبرد تیمی میان «'||coalesce(v_clan_a,'کلن اول')||'» و «'||coalesce(v_clan_b,'کلن دوم')||'» ساخته شد. اعضا می‌توانند برای حضور در ترکیب تیم وارد مسابقه شوند.',
      'system_event','clan_match_opened',
      jsonb_build_object('match_id',new.match_id,'challenge_id',new.challenge_id,
        'room_code',v_room_code,'clan_a_id',new.clan_a_id,'clan_b_id',new.clan_b_id,
        'clan_a_name',v_clan_a,'clan_b_name',v_clan_b));
  end loop;
  return new;
end;
$function$;

drop trigger if exists publish_clan_team_match_opened_event on private.clan_team_matches;
create trigger publish_clan_team_match_opened_event after insert on private.clan_team_matches
for each row execute function private.publish_clan_team_match_opened_event();

create or replace function private.publish_clan_team_player_joined_event()
returns trigger language plpgsql security definer set search_path='' as $function$
declare
  v_team private.clan_team_matches%rowtype; v_clan_id uuid;
  v_name text; v_entrance_key text; v_entrance_title text;
begin
  select * into v_team from private.clan_team_matches where match_id=new.match_id;
  if not found then return new; end if;
  select coalesce(p.display_name,p.username,'بازیکن') into v_name
    from public.profiles p where p.user_id=new.user_id;
  select e.entrance_effect_key into v_entrance_key
    from private.player_cosmetic_equipment e where e.user_id=new.user_id;
  if v_entrance_key is not null then
    select i.title_fa into v_entrance_title from private.game_shop_items i where i.item_key=v_entrance_key;
  end if;
  for v_clan_id in select distinct x from unnest(array[v_team.clan_a_id,v_team.clan_b_id]) as t(x)
  loop
    insert into public.clan_messages(clan_id,sender_id,body,message_type,event_type,event_payload)
    values(v_clan_id,new.user_id,coalesce(v_name,'بازیکن')||' به ترکیب نبرد تیمی پیوست.',
      'system_event','clan_match_player_joined',
      jsonb_build_object('match_id',new.match_id,'joined_clan_id',new.clan_id,
        'player_name',coalesce(v_name,'بازیکن'),'entrance_effect_key',v_entrance_key,
        'entrance_effect_title',v_entrance_title));
  end loop;
  return new;
end;
$function$;

drop trigger if exists publish_clan_team_player_joined_event on private.clan_team_match_players;
create trigger publish_clan_team_player_joined_event after insert on private.clan_team_match_players
for each row execute function private.publish_clan_team_player_joined_event();

create or replace function private.publish_clan_team_match_status_event()
returns trigger language plpgsql security definer set search_path='' as $function$
declare
  v_team private.clan_team_matches%rowtype; v_clan_id uuid;
  v_clan_a text; v_clan_b text; v_event_type text; v_body text;
begin
  if new.status is not distinct from old.status then return new; end if;
  if new.status not in ('in_progress','completed','cancelled') then return new; end if;
  select * into v_team from private.clan_team_matches where match_id=new.id;
  if not found then return new; end if;
  select c.name into v_clan_a from private.clans c where c.id=v_team.clan_a_id;
  select c.name into v_clan_b from private.clans c where c.id=v_team.clan_b_id;
  if new.status='in_progress' then
    v_event_type:='clan_match_started';
    v_body:='نبرد تیمی میان «'||coalesce(v_clan_a,'کلن اول')||'» و «'||coalesce(v_clan_b,'کلن دوم')||'» رسماً آغاز شد!';
  elsif new.status='completed' then
    v_event_type:='clan_match_completed';
    v_body:='نبرد تیمی میان «'||coalesce(v_clan_a,'کلن اول')||'» و «'||coalesce(v_clan_b,'کلن دوم')||'» به پایان رسید.';
  else
    v_event_type:='clan_match_cancelled';
    v_body:='نبرد تیمی میان «'||coalesce(v_clan_a,'کلن اول')||'» و «'||coalesce(v_clan_b,'کلن دوم')||'» لغو شد.';
  end if;
  for v_clan_id in select distinct x from unnest(array[v_team.clan_a_id,v_team.clan_b_id]) as t(x)
  loop
    insert into public.clan_messages(clan_id,sender_id,body,message_type,event_type,event_payload)
    values(v_clan_id,coalesce(new.created_by,v_team.created_by),v_body,'system_event',v_event_type,
      jsonb_build_object('match_id',new.id,'status',new.status,'room_code',new.room_code,
        'clan_a_id',v_team.clan_a_id,'clan_b_id',v_team.clan_b_id,
        'clan_a_name',v_clan_a,'clan_b_name',v_clan_b,
        'clan_a_score',v_team.clan_a_score,'clan_b_score',v_team.clan_b_score,
        'winner_clan_id',v_team.winner_clan_id));
  end loop;
  return new;
end;
$function$;

drop trigger if exists publish_clan_team_match_status_event on public.matches;
create trigger publish_clan_team_match_status_event after update of status on public.matches
for each row execute function private.publish_clan_team_match_status_event();

revoke all on function private.publish_clan_cosmetic_equipment_event() from public,anon,authenticated;
revoke all on function private.publish_clan_team_match_opened_event() from public,anon,authenticated;
revoke all on function private.publish_clan_team_player_joined_event() from public,anon,authenticated;
revoke all on function private.publish_clan_team_match_status_event() from public,anon,authenticated;
