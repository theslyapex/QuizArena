-- Serialize clan team-match participation and prevent one player joining concurrent rooms.
create or replace function private.create_clan_team_match(p_challenge_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_ch private.clan_challenges%rowtype;
 v_my_clan uuid; v_match uuid; v_code text; v_seat integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 perform pg_advisory_xact_lock(hashtextextended(v_user::text,0));
 select clan_id into v_my_clan from private.clan_members where user_id=v_user and left_at is null and role in ('leader','officer');
 if v_my_clan is null then raise exception 'Only clan leaders or officers can create a team match'; end if;
 if exists(select 1 from public.match_players mp join public.matches m on m.id=mp.match_id where mp.user_id=v_user and m.status in ('waiting','countdown','in_progress')) then
  raise exception 'Finish or leave your current match first';
 end if;
 select * into v_ch from private.clan_challenges where id=p_challenge_id and status='active' and starts_at<=now() and ends_at>now() for update;
 if not found or v_my_clan not in (v_ch.challenger_clan_id,v_ch.opponent_clan_id) then raise exception 'Active clan challenge not found' using errcode='42501'; end if;
 if exists(select 1 from private.clan_team_matches ctm join public.matches m on m.id=ctm.match_id where ctm.challenge_id=p_challenge_id and m.status in ('waiting','countdown','in_progress')) then raise exception 'A team match is already open for this challenge'; end if;
 loop
  v_code:='';
  for v_seat in 1..6 loop v_code:=v_code||substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',1+floor(random()*32)::integer,1); end loop;
  exit when not exists(select 1 from public.matches where room_code=v_code);
 end loop;
 insert into public.matches(mode,status,created_by,question_count,per_question_seconds,room_code,max_players,is_ranked)
 values('battle','waiting',v_user,10,15,v_code,8,false) returning id into v_match;
 insert into private.clan_team_matches(match_id,challenge_id,clan_a_id,clan_b_id,created_by)
 values(v_match,p_challenge_id,v_ch.challenger_clan_id,v_ch.opponent_clan_id,v_user);
 insert into public.match_players(match_id,user_id,seat,is_ready) values(v_match,v_user,1,false);
 insert into private.clan_team_match_players(match_id,user_id,clan_id) values(v_match,v_user,v_my_clan);
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 select cm.user_id,'clan_team_match_opened','اتاق نبرد کلنی باز شد','یک مسابقه مستقیم تیمی برای کلن شما ایجاد شده است. برای پیوستن وارد بخش کلن‌ها شو.',
 jsonb_build_object('match_id',v_match,'challenge_id',p_challenge_id,'room_code',v_code)
 from private.clan_members cm where cm.left_at is null and cm.clan_id in (v_ch.challenger_clan_id,v_ch.opponent_clan_id) and cm.user_id<>v_user;
 return jsonb_build_object('success',true,'match_id',v_match,'room_code',v_code,'team_size',4);
end $$;

create or replace function private.join_clan_team_match(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_team private.clan_team_matches%rowtype;
 v_status text; v_my_clan uuid; v_count integer; v_total integer; v_seat integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 perform pg_advisory_xact_lock(hashtextextended(v_user::text,0));
 select clan_id into v_my_clan from private.clan_members where user_id=v_user and left_at is null;
 if v_my_clan is null then raise exception 'Join a clan first'; end if;
 select * into v_team from private.clan_team_matches where match_id=p_match_id;
 if not found or v_my_clan not in (v_team.clan_a_id,v_team.clan_b_id) then raise exception 'This match is not open to your clan' using errcode='42501'; end if;
 if exists(select 1 from private.clan_team_match_players where match_id=p_match_id and user_id=v_user) then return jsonb_build_object('success',true,'already_joined',true,'match_id',p_match_id); end if;
 if exists(select 1 from public.match_players mp join public.matches m on m.id=mp.match_id where mp.user_id=v_user and m.status in ('waiting','countdown','in_progress')) then raise exception 'Finish or leave your current match first'; end if;
 if not exists(select 1 from private.clan_challenges c where c.id=v_team.challenge_id and c.status='active' and c.ends_at>now()) then raise exception 'The clan challenge has ended'; end if;
 select status into v_status from public.matches where id=p_match_id for update;
 if v_status<>'waiting' then raise exception 'Team match registration is closed'; end if;
 select count(*) into v_count from private.clan_team_match_players where match_id=p_match_id and clan_id=v_my_clan;
 select count(*) into v_total from private.clan_team_match_players where match_id=p_match_id;
 if v_count>=4 or v_total>=8 then raise exception 'Your team is full'; end if;
 v_seat:=v_total+1;
 insert into public.match_players(match_id,user_id,seat,is_ready) values(p_match_id,v_user,v_seat,false);
 insert into private.clan_team_match_players(match_id,user_id,clan_id) values(p_match_id,v_user,v_my_clan);
 return jsonb_build_object('success',true,'match_id',p_match_id,'team_size',4);
end $$;
