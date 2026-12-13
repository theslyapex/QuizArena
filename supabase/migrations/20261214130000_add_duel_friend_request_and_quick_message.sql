create table if not exists public.duel_social_messages (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  sender_user_id uuid not null references auth.users(id) on delete cascade,
  recipient_user_id uuid not null references auth.users(id) on delete cascade,
  message text not null check (char_length(message) between 1 and 25),
  created_at timestamptz not null default now(),
  seen_at timestamptz,
  constraint duel_social_messages_distinct_players check(sender_user_id<>recipient_user_id),
  constraint duel_social_messages_one_per_duel unique(match_id,sender_user_id,recipient_user_id)
);
create index if not exists duel_social_messages_recipient_unseen_idx
 on public.duel_social_messages(recipient_user_id,created_at desc) where seen_at is null;
alter table public.duel_social_messages enable row level security;
revoke all on public.duel_social_messages from anon,authenticated;
create or replace function public.send_duel_social_message(p_match_id uuid,p_target_user_id uuid,p_message text)
returns jsonb language plpgsql security definer set search_path='' as $function$
declare
 v_me uuid:=auth.uid(); v_match public.matches%rowtype; v_low uuid; v_high uuid;
 v_friend public.friendships%rowtype; v_friend_status text:='requested';
 v_message_id uuid; v_sender_name text; v_text text:=btrim(coalesce(p_message,''));
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if p_target_user_id is null or p_target_user_id=v_me then raise exception 'Invalid opponent' using errcode='22023'; end if;
 if char_length(v_text)<1 or char_length(v_text)>25 then raise exception 'Message must contain 1 to 25 characters' using errcode='22023'; end if;
 select * into v_match from public.matches where id=p_match_id;
 if not found or v_match.mode<>'duel' or v_match.status<>'in_progress' then raise exception 'Social messages are only available during an active one-to-one duel' using errcode='55000'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me)
 or not exists(select 1 from public.match_players where match_id=p_match_id and user_id=p_target_user_id) then
 raise exception 'Both users must be participants in this duel' using errcode='42501'; end if;
 v_low:=least(v_me,p_target_user_id); v_high:=greatest(v_me,p_target_user_id);
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_low::text||':'||v_high::text,0));
 select * into v_friend from public.friendships where user_low=v_low and user_high=v_high for update;
 if found then
  if v_friend.status='blocked' then raise exception 'Friendship is blocked' using errcode='42501'; end if;
  if v_friend.status='accepted' then v_friend_status:='already_friends';
  elsif v_friend.requested_by=v_me then v_friend_status:='request_pending';
  else
   update public.friendships set status='accepted',updated_at=now() where id=v_friend.id;
   v_friend_status:='accepted';
   insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
   select p_target_user_id,'friend_request_accepted','درخواست دوستی پذیرفته شد',coalesce(pr.display_name,'حریف مسابقه')||' درخواست دوستی تو را پذیرفت.',
    jsonb_build_object('user_id',v_me,'match_id',p_match_id) from public.profiles pr where pr.user_id=v_me;
  end if;
 else
  insert into public.friendships(user_low,user_high,requested_by,status) values(v_low,v_high,v_me,'pending');
  v_friend_status:='requested';
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  select p_target_user_id,'friend_request','درخواست دوستی',coalesce(pr.display_name,'حریف مسابقه')||' هنگام مسابقه برایت درخواست دوستی فرستاد.',
   jsonb_build_object('from_user_id',v_me,'match_id',p_match_id) from public.profiles pr where pr.user_id=v_me;
 end if;
 select coalesce(display_name,username,'بازیکن') into v_sender_name from public.profiles where user_id=v_me;
 insert into public.duel_social_messages(match_id,sender_user_id,recipient_user_id,message) values(p_match_id,v_me,p_target_user_id,v_text) returning id into v_message_id;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 values(p_target_user_id,'duel_social_message','پیام ویژه از حریف',coalesce(v_sender_name,'حریف')||': '||v_text,
 jsonb_build_object('message_id',v_message_id,'match_id',p_match_id,'sender_user_id',v_me,'sender_name',v_sender_name,'message',v_text));
 return jsonb_build_object('success',true,'message_id',v_message_id,'friend_status',v_friend_status);
end;
$function$;
create or replace function public.get_my_duel_social_messages(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $function$
declare v_me uuid:=auth.uid(); v_match public.matches%rowtype; v_messages jsonb;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_match from public.matches where id=p_match_id;
 if not found or v_match.mode<>'duel' then raise exception 'Invalid duel' using errcode='22023'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me) then raise exception 'Only duel participants can read messages' using errcode='42501'; end if;
 with unseen as (
  select m.id,m.sender_user_id,m.message,m.created_at,coalesce(p.display_name,p.username,'حریف') sender_name
  from public.duel_social_messages m join public.profiles p on p.user_id=m.sender_user_id
  where m.match_id=p_match_id and m.recipient_user_id=v_me and m.seen_at is null order by m.created_at asc for update of m
 ), marked as (update public.duel_social_messages m set seen_at=now() from unseen u where m.id=u.id returning m.id)
 select coalesce(jsonb_agg(jsonb_build_object('id',u.id,'sender_user_id',u.sender_user_id,'sender_name',u.sender_name,'message',u.message,'created_at',u.created_at) order by u.created_at),'[]'::jsonb)
 into v_messages from unseen u;
 return v_messages;
end;
$function$;
revoke all on function public.send_duel_social_message(uuid,uuid,text) from public,anon;
revoke all on function public.get_my_duel_social_messages(uuid) from public,anon;
grant execute on function public.send_duel_social_message(uuid,uuid,text) to authenticated;
grant execute on function public.get_my_duel_social_messages(uuid) to authenticated;
