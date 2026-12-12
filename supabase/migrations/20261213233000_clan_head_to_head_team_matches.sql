-- Head-to-head clan team matches using the existing battle engine.
create table if not exists private.clan_team_matches (
  match_id uuid primary key references public.matches(id) on delete cascade,
  challenge_id uuid not null references private.clan_challenges(id) on delete cascade,
  clan_a_id uuid not null references private.clans(id),
  clan_b_id uuid not null references private.clans(id),
  winner_clan_id uuid references private.clans(id),
  clan_a_score bigint not null default 0,
  clan_b_score bigint not null default 0,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  check (clan_a_id <> clan_b_id)
);
create table if not exists private.clan_team_match_players (
  match_id uuid not null references private.clan_team_matches(match_id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  clan_id uuid not null references private.clans(id),
  joined_at timestamptz not null default now(),
  primary key(match_id,user_id)
);
alter table private.clan_team_matches enable row level security;
alter table private.clan_team_match_players enable row level security;
revoke all on private.clan_team_matches,private.clan_team_match_players from public,anon,authenticated;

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
 where id=p_challenge_id and status='active' and starts_at<=now() and ends_at>now()
 for update;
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
 return jsonb_build_object('success',true,'match_id',v_match,'room_code',v_code,'team_size',4);
end $$;

create or replace function private.join_clan_team_match(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 v_user uuid:=auth.uid(); v_team private.clan_team_matches%rowtype;
 v_status text; v_my_clan uuid; v_count integer; v_total integer; v_seat integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select clan_id into v_my_clan from private.clan_members where user_id=v_user and left_at is null;
 if v_my_clan is null then raise exception 'Join a clan first'; end if;
 select * into v_team from private.clan_team_matches where match_id=p_match_id;
 if not found or v_my_clan not in (v_team.clan_a_id,v_team.clan_b_id) then
  raise exception 'This match is not open to your clan' using errcode='42501';
 end if;
 select status into v_status from public.matches where id=p_match_id for update;
 if v_status<>'waiting' then raise exception 'Team match registration is closed'; end if;
 if exists(select 1 from private.clan_team_match_players where match_id=p_match_id and user_id=v_user) then
  return jsonb_build_object('success',true,'already_joined',true,'match_id',p_match_id);
 end if;
 select count(*) into v_count from private.clan_team_match_players where match_id=p_match_id and clan_id=v_my_clan;
 select count(*) into v_total from private.clan_team_match_players where match_id=p_match_id;
 if v_count>=4 or v_total>=8 then raise exception 'Your team is full'; end if;
 v_seat:=v_total+1;
 insert into public.match_players(match_id,user_id,seat,is_ready) values(p_match_id,v_user,v_seat,false);
 insert into private.clan_team_match_players(match_id,user_id,clan_id) values(p_match_id,v_user,v_my_clan);
 return jsonb_build_object('success',true,'match_id',p_match_id,'team_size',4);
end $$;

create or replace function private.get_my_clan_team_matches()
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_clan uuid; v_result jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select clan_id into v_clan from private.clan_members where user_id=v_user and left_at is null;
 if v_clan is null then return '[]'::jsonb; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
  'match_id',m.id,'challenge_id',ctm.challenge_id,'room_code',m.room_code,'status',m.status,
  'clan_a_id',ctm.clan_a_id,'clan_b_id',ctm.clan_b_id,
  'clan_a_name',a.name,'clan_a_tag',a.tag,'clan_b_name',b.name,'clan_b_tag',b.tag,
  'clan_a_score',ctm.clan_a_score,'clan_b_score',ctm.clan_b_score,
  'winner_clan_id',ctm.winner_clan_id,'my_clan_id',v_clan,
  'my_joined',exists(select 1 from private.clan_team_match_players x where x.match_id=m.id and x.user_id=v_user),
  'my_team_count',(select count(*) from private.clan_team_match_players x where x.match_id=m.id and x.clan_id=v_clan),
  'opponent_team_count',(select count(*) from private.clan_team_match_players x where x.match_id=m.id and x.clan_id<>v_clan),
  'total_players',(select count(*) from private.clan_team_match_players x where x.match_id=m.id)
 ) order by m.created_at desc),'[]'::jsonb) into v_result
 from private.clan_team_matches ctm join public.matches m on m.id=ctm.match_id
 join private.clans a on a.id=ctm.clan_a_id join private.clans b on b.id=ctm.clan_b_id
 where v_clan in (ctm.clan_a_id,ctm.clan_b_id)
 and m.status in ('waiting','countdown','in_progress','completed')
 and m.created_at>now()-interval '30 days';
 return v_result;
end $$;

create or replace function private.get_clan_team_match_overview(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_team private.clan_team_matches%rowtype; v_data jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_team from private.clan_team_matches where match_id=p_match_id;
 if not found or not exists(select 1 from private.clan_team_match_players where match_id=p_match_id and user_id=v_user) then
  raise exception 'You are not a participant in this team match' using errcode='42501';
 end if;
 select jsonb_build_object(
  'match_id',p_match_id,'clan_a_id',v_team.clan_a_id,'clan_b_id',v_team.clan_b_id,
  'clan_a_name',a.name,'clan_a_tag',a.tag,'clan_b_name',b.name,'clan_b_tag',b.tag,
  'clan_a_score',coalesce(sum(mp.score) filter(where x.clan_id=v_team.clan_a_id),0),
  'clan_b_score',coalesce(sum(mp.score) filter(where x.clan_id=v_team.clan_b_id),0),
  'winner_clan_id',v_team.winner_clan_id,
  'teams',(select jsonb_agg(jsonb_build_object('clan_id',t.clan_id,'user_id',t.user_id,'display_name',p.display_name,'score',mpp.score,'is_ready',mpp.is_ready) order by t.clan_id,mpp.seat)
   from private.clan_team_match_players t join public.match_players mpp on mpp.match_id=t.match_id and mpp.user_id=t.user_id
   join public.profiles p on p.user_id=t.user_id where t.match_id=p_match_id)
 ) into v_data
 from private.clans a cross join private.clans b
 left join private.clan_team_match_players x on x.match_id=p_match_id
 left join public.match_players mp on mp.match_id=x.match_id and mp.user_id=x.user_id
 where a.id=v_team.clan_a_id and b.id=v_team.clan_b_id
 group by a.name,a.tag,b.name,b.tag;
 return v_data;
end $$;

create or replace function private.guard_clan_team_match_start()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_team private.clan_team_matches%rowtype; v_a integer; v_b integer;
begin
 if new.status<>'countdown' or old.status='countdown' then return new; end if;
 select * into v_team from private.clan_team_matches where match_id=new.id;
 if not found then return new; end if;
 select count(*) filter(where clan_id=v_team.clan_a_id),count(*) filter(where clan_id=v_team.clan_b_id)
 into v_a,v_b from private.clan_team_match_players where match_id=new.id;
 if v_a<2 or v_b<2 then raise exception 'A clan team match requires at least two players on each side' using errcode='23514'; end if;
 if v_a>4 or v_b>4 then raise exception 'A team can have at most four players'; end if;
 return new;
end $$;

create or replace function private.finalize_clan_team_match()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_team private.clan_team_matches%rowtype; v_a bigint; v_b bigint; v_winner uuid;
begin
 if old.status='completed' or new.status<>'completed' then return new; end if;
 select * into v_team from private.clan_team_matches where match_id=new.id;
 if not found then return new; end if;
 select coalesce(sum(mp.score) filter(where x.clan_id=v_team.clan_a_id),0),
        coalesce(sum(mp.score) filter(where x.clan_id=v_team.clan_b_id),0)
 into v_a,v_b from private.clan_team_match_players x
 join public.match_players mp on mp.match_id=x.match_id and mp.user_id=x.user_id where x.match_id=new.id;
 if v_a>v_b then v_winner:=v_team.clan_a_id;
 elsif v_b>v_a then v_winner:=v_team.clan_b_id; end if;
 update private.clan_team_matches set clan_a_score=v_a,clan_b_score=v_b,winner_clan_id=v_winner where match_id=new.id;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 select cm.user_id,'clan_team_match_result','نتیجه مسابقه تیمی مشخص شد',
  case when v_winner is null then 'مسابقه تیمی به تساوی رسید.'
       when v_winner=cm.clan_id then 'کلن شما در مسابقه تیمی پیروز شد!'
       else 'مسابقه تیمی با پیروزی کلن حریف پایان یافت.' end,
  jsonb_build_object('match_id',new.id,'winner_clan_id',v_winner,'clan_a_score',v_a,'clan_b_score',v_b)
 from private.clan_team_match_players cm where cm.match_id=new.id;
 return new;
end $$;

drop trigger if exists guard_clan_team_match_start on public.matches;
create trigger guard_clan_team_match_start before update of status on public.matches
for each row execute function private.guard_clan_team_match_start();
drop trigger if exists finalize_clan_team_match on public.matches;
create trigger finalize_clan_team_match after update of status on public.matches
for each row execute function private.finalize_clan_team_match();

create or replace function public.create_clan_team_match(p_challenge_id uuid) returns jsonb language sql security definer set search_path='' as $$ select private.create_clan_team_match(p_challenge_id) $$;
create or replace function public.join_clan_team_match(p_match_id uuid) returns jsonb language sql security definer set search_path='' as $$ select private.join_clan_team_match(p_match_id) $$;
create or replace function public.get_my_clan_team_matches() returns jsonb language sql security definer set search_path='' as $$ select private.get_my_clan_team_matches() $$;
create or replace function public.get_clan_team_match_overview(p_match_id uuid) returns jsonb language sql security definer set search_path='' as $$ select private.get_clan_team_match_overview(p_match_id) $$;
revoke all on function public.create_clan_team_match(uuid),public.join_clan_team_match(uuid),public.get_my_clan_team_matches(),public.get_clan_team_match_overview(uuid) from public,anon;
grant execute on function public.create_clan_team_match(uuid),public.join_clan_team_match(uuid),public.get_my_clan_team_matches(),public.get_clan_team_match_overview(uuid) to authenticated;
revoke all on function private.create_clan_team_match(uuid),private.join_clan_team_match(uuid),private.get_my_clan_team_matches(),private.get_clan_team_match_overview(uuid),private.guard_clan_team_match_start(),private.finalize_clan_team_match() from public,anon,authenticated;
