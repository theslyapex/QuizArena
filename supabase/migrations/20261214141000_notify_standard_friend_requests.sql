create or replace function public.send_friend_request(p_target_user_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_me uuid:=auth.uid(); v_low uuid; v_high uuid; v_existing public.friendships%rowtype;
 v_name text; v_avatar text;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if p_target_user_id is null or p_target_user_id=v_me then raise exception 'Invalid target' using errcode='22023'; end if;
 if not exists(select 1 from public.profiles where user_id=p_target_user_id) then raise exception 'Player not found' using errcode='P0002'; end if;
 v_low:=least(v_me,p_target_user_id); v_high:=greatest(v_me,p_target_user_id);
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_low::text||':'||v_high::text,0));
 select * into v_existing from public.friendships where user_low=v_low and user_high=v_high for update;
 if found then
  if v_existing.status='accepted' then return jsonb_build_object('success',true,'status','already_friends'); end if;
  if v_existing.status='blocked' then raise exception 'Friendship is blocked' using errcode='42501'; end if;
  if v_existing.status='pending' then return jsonb_build_object('success',true,'status','pending'); end if;
  update public.friendships set requested_by=v_me,status='pending',updated_at=now() where id=v_existing.id;
 else
  insert into public.friendships(user_low,user_high,requested_by,status) values(v_low,v_high,v_me,'pending');
 end if;
 select coalesce(display_name,username,'بازیکن'),avatar_path into v_name,v_avatar from public.profiles where user_id=v_me;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 values(p_target_user_id,'friend_request','درخواست دوستی',v_name||' برایت درخواست دوستی فرستاد.',
  jsonb_build_object('from_user_id',v_me,'sender_user_id',v_me,'sender_avatar_path',v_avatar));
 return jsonb_build_object('success',true,'status','requested');
end $$;
revoke all on function public.send_friend_request(uuid) from public,anon;
grant execute on function public.send_friend_request(uuid) to authenticated;