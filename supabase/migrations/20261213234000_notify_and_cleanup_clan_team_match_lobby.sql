-- Notify all clan members when a direct team room opens, and clean up roster seats on lobby exit.
create or replace function private.create_clan_team_match(p_challenge_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 v_user uuid:=auth.uid(); v_ch private.clan_challenges%rowtype;
 v_my_clan uuid; v_match uuid; v_code text; v_seat integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select clan_id into v_my_clan from private.clan_members
 where user_id=v_user and left_at is null and role in ('leader','officer');
 if v_my_clan is null then raise exception 'Only clan leaders or officers can create a team match'; end if;
 select * into v_ch from private.clan_challenges
 where id=p_challenge_id and status='active' and starts_at<=now() and ends_at>now() for update;
 if not found or v_my_clan not in (v_ch.challenger_clan_id,v_ch.opponent_clan_id) then
  raise exception 'Active clan challenge not found' using errcode='42501';
 end if;
 if exists(select 1 from private.clan_team_matches ctm join public.matches m on m.id=ctm.match_id
  where ctm.challenge_id=p_challenge_id and m.status in ('waiting','countdown','in_progress')) then
  raise exception 'A team match is already open for this challenge';
 end if;
 loop
  v_code:='';
  for v_seat in 1..6 loop
   v_code:=v_code||substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',1+floor(random()*32)::integer,1);
  end loop;
  exit when not exists(select 1 from public.matches where room_code=v_code);
 end loop;
 insert into public.matches(mode,status,created_by,question_count,per_question_seconds,room_code,max_players,is_ranked)
 values('battle','waiting',v_user,10,15,v_code,8,false) returning id into v_match;
 insert into private.clan_team_matches(match_id,challenge_id,clan_a_id,clan_b_id,created_by)
 values(v_match,p_challenge_id,v_ch.challenger_clan_id,v_ch.opponent_clan_id,v_user);
 insert into public.match_players(match_id,user_id,seat,is_ready) values(v_match,v_user,1,false);
 insert into private.clan_team_match_players(match_id,user_id,clan_id) values(v_match,v_user,v_my_clan);
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 select cm.user_id,'clan_team_match_opened','اتاق نبرد کلنی باز شد',
  'یک مسابقه مستقیم ۴ در برابر ۴ برای کلن شما ایجاد شده است. برای پیوستن وارد بخش کلن‌ها شو.',
  jsonb_build_object('match_id',v_match,'challenge_id',p_challenge_id,'room_code',v_code)
 from private.clan_members cm where cm.left_at is null
 and cm.clan_id in (v_ch.challenger_clan_id,v_ch.opponent_clan_id) and cm.user_id<>v_user;
 return jsonb_build_object('success',true,'match_id',v_match,'room_code',v_code,'team_size',4);
end $$;

create or replace function private.cleanup_clan_team_match_departure()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_status text;
begin
 select status into v_status from public.matches where id=old.match_id;
 if v_status='waiting' then
  delete from private.clan_team_match_players where match_id=old.match_id and user_id=old.user_id;
  with numbered as (
   select user_id,row_number() over(order by seat,joined_at)::smallint new_seat
   from public.match_players where match_id=old.match_id
  )
  update public.match_players mp set seat=numbered.new_seat
  from numbered where mp.match_id=old.match_id and mp.user_id=numbered.user_id;
 end if;
 return old;
end $$;
drop trigger if exists cleanup_clan_team_match_departure on public.match_players;
create trigger cleanup_clan_team_match_departure after delete on public.match_players
for each row execute function private.cleanup_clan_team_match_departure();
revoke all on function private.cleanup_clan_team_match_departure() from public,anon,authenticated;
