alter table public.clan_messages
  add column if not exists sender_cosmetics jsonb not null default '{}'::jsonb;

create or replace function public.send_clan_chat_message(
  p_clan_id uuid,
  p_body text,
  p_reply_to_id uuid default null
)
returns jsonb language plpgsql security definer set search_path='' as $function$
declare
  v_user uuid:=auth.uid(); v_id uuid; v_body text:=btrim(coalesce(p_body,''));
  v_cosmetics jsonb;
begin
  if v_user is null or not private.is_active_clan_member(p_clan_id,v_user) then
    raise exception 'Not an active clan member' using errcode='42501';
  end if;
  if char_length(v_body)<1 or char_length(v_body)>2000 then
    raise exception 'Message must be 1-2000 characters';
  end if;
  if p_reply_to_id is not null and not exists(
    select 1 from public.clan_messages where id=p_reply_to_id and clan_id=p_clan_id
  ) then raise exception 'Reply target not found'; end if;
  select jsonb_build_object(
    'profile_frame_key',e.profile_frame_key,
    'chat_effect_key',e.chat_effect_key,
    'entrance_effect_key',e.entrance_effect_key,
    'shams_badge_key',e.shams_badge_key
  ) into v_cosmetics
  from (select v_user as user_id) u
  left join private.player_cosmetic_equipment e on e.user_id=u.user_id;
  insert into public.clan_messages(clan_id,sender_id,body,reply_to_id,sender_cosmetics)
  values(p_clan_id,v_user,v_body,p_reply_to_id,coalesce(v_cosmetics,'{}'::jsonb))
  returning id into v_id;
  return jsonb_build_object('success',true,'message_id',v_id);
end;
$function$;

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
      'profile_frame_key',case when m.sender_cosmetics ? 'profile_frame_key'
        then m.sender_cosmetics->>'profile_frame_key' else ce.profile_frame_key end,
      'chat_effect_key',case when m.sender_cosmetics ? 'chat_effect_key'
        then m.sender_cosmetics->>'chat_effect_key' else ce.chat_effect_key end,
      'entrance_effect_key',case when m.sender_cosmetics ? 'entrance_effect_key'
        then m.sender_cosmetics->>'entrance_effect_key' else ce.entrance_effect_key end,
      'shams_badge_key',case when m.sender_cosmetics ? 'shams_badge_key'
        then m.sender_cosmetics->>'shams_badge_key' else ce.shams_badge_key end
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
