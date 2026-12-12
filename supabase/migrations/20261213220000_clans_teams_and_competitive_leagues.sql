-- Clans, team memberships, join requests, weekly clan league and clan-vs-clan challenges.
create table if not exists private.clans (
 id uuid primary key default gen_random_uuid(), name text not null, tag text not null unique,
 description text not null default '', owner_user_id uuid not null references auth.users(id) on delete restrict,
 is_open boolean not null default true, member_limit integer not null default 30 check(member_limit between 5 and 50),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(), archived_at timestamptz
);
create table if not exists private.clan_members (
 clan_id uuid not null references private.clans(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 role text not null default 'member' check(role in ('leader','officer','member')),
 joined_at timestamptz not null default now(), left_at timestamptz, primary key(clan_id,user_id)
);
create unique index if not exists clan_members_one_active_clan_per_user on private.clan_members(user_id) where left_at is null;
create index if not exists clan_members_active_by_clan on private.clan_members(clan_id,joined_at) where left_at is null;
create table if not exists private.clan_join_requests (
 id uuid primary key default gen_random_uuid(), clan_id uuid not null references private.clans(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 status text not null default 'pending' check(status in ('pending','approved','rejected','cancelled')),
 created_at timestamptz not null default now(), reviewed_at timestamptz, reviewed_by uuid references auth.users(id),
 unique(clan_id,user_id)
);
create index if not exists clan_join_requests_pending on private.clan_join_requests(clan_id,created_at) where status='pending';
create table if not exists private.clan_weekly_stats (
 clan_id uuid not null references private.clans(id) on delete cascade, week_start date not null,
 points integer not null default 0, wins integer not null default 0, matches integer not null default 0,
 updated_at timestamptz not null default now(), primary key(clan_id,week_start)
);
create table if not exists private.clan_challenges (
 id uuid primary key default gen_random_uuid(), challenger_clan_id uuid not null references private.clans(id) on delete cascade,
 opponent_clan_id uuid not null references private.clans(id) on delete cascade, created_by uuid not null references auth.users(id),
 status text not null default 'pending' check(status in ('pending','active','finished','declined','cancelled')),
 starts_at timestamptz, ends_at timestamptz, created_at timestamptz not null default now(),
 check(challenger_clan_id<>opponent_clan_id)
);
create index if not exists clan_challenges_by_clan on private.clan_challenges(challenger_clan_id,status,created_at desc);
create index if not exists clan_challenges_by_opponent on private.clan_challenges(opponent_clan_id,status,created_at desc);
create table if not exists private.clan_match_contributions (
 match_id uuid not null references public.matches(id) on delete cascade, clan_id uuid not null references private.clans(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade, challenge_id uuid not null references private.clan_challenges(id) on delete cascade,
 points integer not null, won boolean not null default false, created_at timestamptz not null default now(),
 primary key(match_id,clan_id,user_id,challenge_id)
);
alter table private.clans enable row level security;
alter table private.clan_members enable row level security;
alter table private.clan_join_requests enable row level security;
alter table private.clan_weekly_stats enable row level security;
alter table private.clan_challenges enable row level security;
alter table private.clan_match_contributions enable row level security;
revoke all on private.clans,private.clan_members,private.clan_join_requests,private.clan_weekly_stats,private.clan_challenges,private.clan_match_contributions from public,anon,authenticated;

create or replace function private.create_clan(p_name text,p_tag text,p_description text default '',p_is_open boolean default true)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_clan uuid; v_name text:=btrim(p_name); v_tag text:=upper(btrim(p_tag));
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if char_length(v_name)<3 or char_length(v_name)>24 then raise exception 'Clan name must be 3-24 characters'; end if;
 if v_tag !~ '^[A-Z0-9]{3,5}$' then raise exception 'Clan tag must be 3-5 letters or numbers'; end if;
 perform pg_advisory_xact_lock(hashtextextended(v_user::text,0));
 if exists(select 1 from private.clan_members where user_id=v_user and left_at is null) then raise exception 'You already belong to a clan'; end if;
 insert into private.clans(name,tag,description,owner_user_id,is_open) values(v_name,v_tag,coalesce(left(btrim(p_description),240),''),v_user,coalesce(p_is_open,true)) returning id into v_clan;
 insert into private.clan_members(clan_id,user_id,role) values(v_clan,v_user,'leader');
 return jsonb_build_object('success',true,'clan_id',v_clan);
end $$;

create or replace function private.request_clan_join(p_clan_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_clan private.clans%rowtype;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 perform pg_advisory_xact_lock(hashtextextended(v_user::text,0));
 if exists(select 1 from private.clan_members where user_id=v_user and left_at is null) then raise exception 'Leave your current clan first'; end if;
 select * into v_clan from private.clans where id=p_clan_id and archived_at is null;
 if not found then raise exception 'Clan not found'; end if;
 if not v_clan.is_open then raise exception 'This clan is invite-only'; end if;
 if (select count(*) from private.clan_members where clan_id=p_clan_id and left_at is null)>=v_clan.member_limit then raise exception 'Clan is full'; end if;
 insert into private.clan_join_requests(clan_id,user_id,status) values(p_clan_id,v_user,'pending')
 on conflict(clan_id,user_id) do update set status='pending',created_at=now(),reviewed_at=null,reviewed_by=null;
 return jsonb_build_object('success',true,'requested',true);
end $$;

create or replace function private.review_clan_join_request(p_request_id uuid,p_approve boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_req private.clan_join_requests%rowtype; v_clan private.clans%rowtype;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select r.* into v_req from private.clan_join_requests r where r.id=p_request_id for update;
 if not found then raise exception 'Request not found'; end if;
 if not exists(select 1 from private.clan_members where clan_id=v_req.clan_id and user_id=v_user and left_at is null and role in ('leader','officer')) then raise exception 'Not allowed' using errcode='42501'; end if;
 if v_req.status<>'pending' then raise exception 'Request already reviewed'; end if;
 select * into v_clan from private.clans where id=v_req.clan_id for update;
 if p_approve then
  perform pg_advisory_xact_lock(hashtextextended(v_req.user_id::text,0));
  if exists(select 1 from private.clan_members where user_id=v_req.user_id and left_at is null) then raise exception 'Player already belongs to another clan'; end if;
  if (select count(*) from private.clan_members where clan_id=v_req.clan_id and left_at is null)>=v_clan.member_limit then raise exception 'Clan is full'; end if;
  insert into private.clan_members(clan_id,user_id,role) values(v_req.clan_id,v_req.user_id,'member');
  update private.clan_join_requests set status='approved',reviewed_at=now(),reviewed_by=v_user where id=p_request_id;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload) values(v_req.user_id,'clan_join_approved','درخواست عضویت پذیرفته شد','به کلن «'||v_clan.name||'» پیوستی.',jsonb_build_object('clan_id',v_clan.id));
 else update private.clan_join_requests set status='rejected',reviewed_at=now(),reviewed_by=v_user where id=p_request_id;
 end if;
 return jsonb_build_object('success',true,'approved',p_approve);
end $$;

create or replace function private.leave_clan()
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_member private.clan_members%rowtype; v_count integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_member from private.clan_members where user_id=v_user and left_at is null for update;
 if not found then raise exception 'You are not in a clan'; end if;
 select count(*) into v_count from private.clan_members where clan_id=v_member.clan_id and left_at is null;
 if v_member.role='leader' and v_count>1 then raise exception 'Transfer leadership before leaving'; end if;
 update private.clan_members set left_at=now() where clan_id=v_member.clan_id and user_id=v_user and left_at is null;
 if v_member.role='leader' then update private.clans set archived_at=now(),updated_at=now() where id=v_member.clan_id; end if;
 update private.clan_join_requests set status='cancelled' where user_id=v_user and status='pending';
 return jsonb_build_object('success',true);
end $$;

create or replace function private.transfer_clan_leadership(p_user_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_clan uuid;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select clan_id into v_clan from private.clan_members where user_id=v_user and left_at is null and role='leader' for update;
 if v_clan is null then raise exception 'Only the leader can transfer leadership' using errcode='42501'; end if;
 if not exists(select 1 from private.clan_members where clan_id=v_clan and user_id=p_user_id and left_at is null) then raise exception 'Target must be an active member'; end if;
 update private.clan_members set role='officer' where clan_id=v_clan and user_id=v_user and left_at is null;
 update private.clan_members set role='leader' where clan_id=v_clan and user_id=p_user_id and left_at is null;
 update private.clans set owner_user_id=p_user_id,updated_at=now() where id=v_clan;
 return jsonb_build_object('success',true);
end $$;

create or replace function private.create_clan_challenge(p_opponent_clan_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_my_clan uuid; v_id uuid;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select clan_id into v_my_clan from private.clan_members where user_id=v_user and left_at is null and role in ('leader','officer');
 if v_my_clan is null then raise exception 'Only clan leaders and officers can challenge'; end if;
 if v_my_clan=p_opponent_clan_id then raise exception 'Cannot challenge your own clan'; end if;
 if not exists(select 1 from private.clans where id=p_opponent_clan_id and archived_at is null) then raise exception 'Opponent clan not found'; end if;
 if exists(select 1 from private.clan_challenges where status in ('pending','active') and ((challenger_clan_id=v_my_clan and opponent_clan_id=p_opponent_clan_id) or (challenger_clan_id=p_opponent_clan_id and opponent_clan_id=v_my_clan))) then raise exception 'An active challenge already exists'; end if;
 insert into private.clan_challenges(challenger_clan_id,opponent_clan_id,created_by) values(v_my_clan,p_opponent_clan_id,v_user) returning id into v_id;
 return jsonb_build_object('success',true,'challenge_id',v_id);
end $$;

create or replace function private.respond_clan_challenge(p_challenge_id uuid,p_accept boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_c private.clan_challenges%rowtype; v_my_clan uuid;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select clan_id into v_my_clan from private.clan_members where user_id=v_user and left_at is null and role in ('leader','officer');
 select * into v_c from private.clan_challenges where id=p_challenge_id for update;
 if not found or v_c.status<>'pending' or v_c.opponent_clan_id<>v_my_clan then raise exception 'Challenge unavailable' using errcode='42501'; end if;
 if p_accept then update private.clan_challenges set status='active',starts_at=now(),ends_at=now()+interval '7 days' where id=p_challenge_id;
 else update private.clan_challenges set status='declined' where id=p_challenge_id; end if;
 return jsonb_build_object('success',true,'accepted',p_accept);
end $$;

create or replace function private.update_clan_profile(p_name text,p_description text,p_is_open boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_clan uuid;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select clan_id into v_clan from private.clan_members where user_id=v_user and left_at is null and role='leader';
 if v_clan is null then raise exception 'Only the leader can edit clan details' using errcode='42501'; end if;
 if char_length(btrim(p_name))<3 or char_length(btrim(p_name))>24 then raise exception 'Clan name must be 3-24 characters'; end if;
 update private.clans set name=btrim(p_name),description=left(btrim(p_description),240),is_open=p_is_open,updated_at=now() where id=v_clan;
 return jsonb_build_object('success',true);
end $$;

create or replace function private.get_clan_hub()
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_clan_id uuid; v_clan jsonb; v_members jsonb; v_requests jsonb; v_challenges jsonb; v_leaderboard jsonb; v_week date;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 v_week:=date_trunc('week',now() at time zone 'Asia/Tehran')::date;
 select clan_id into v_clan_id from private.clan_members where user_id=v_user and left_at is null limit 1;
 if v_clan_id is not null then
  select jsonb_build_object('id',c.id,'name',c.name,'tag',c.tag,'description',c.description,'is_open',c.is_open,'member_limit',c.member_limit,'created_at',c.created_at,'role',m.role,'owner_user_id',c.owner_user_id,'week_points',coalesce(s.points,0),'week_wins',coalesce(s.wins,0),'week_matches',coalesce(s.matches,0))
  into v_clan from private.clans c join private.clan_members m on m.clan_id=c.id and m.user_id=v_user and m.left_at is null
  left join private.clan_weekly_stats s on s.clan_id=c.id and s.week_start=v_week where c.id=v_clan_id;
  select coalesce(jsonb_agg(jsonb_build_object('user_id',m.user_id,'role',m.role,'joined_at',m.joined_at,'username',p.username,'display_name',p.display_name,'level',p.level,'xp',p.xp) order by case m.role when 'leader' then 0 when 'officer' then 1 else 2 end,m.joined_at),'[]'::jsonb)
  into v_members from private.clan_members m join public.profiles p on p.user_id=m.user_id where m.clan_id=v_clan_id and m.left_at is null;
  if exists(select 1 from private.clan_members where clan_id=v_clan_id and user_id=v_user and left_at is null and role in ('leader','officer')) then
   select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'user_id',r.user_id,'username',p.username,'display_name',p.display_name,'created_at',r.created_at) order by r.created_at),'[]'::jsonb)
   into v_requests from private.clan_join_requests r join public.profiles p on p.user_id=r.user_id where r.clan_id=v_clan_id and r.status='pending';
  else v_requests:='[]'::jsonb; end if;
 else v_clan:=null; v_members:='[]'::jsonb; v_requests:='[]'::jsonb; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'challenger_clan_id',c.challenger_clan_id,'opponent_clan_id',c.opponent_clan_id,'challenger_name',a.name,'challenger_tag',a.tag,'opponent_name',b.name,'opponent_tag',b.tag,'status',case when c.status='active' and c.ends_at<=now() then 'finished' else c.status end,'starts_at',c.starts_at,'ends_at',c.ends_at,'my_score',coalesce((select sum(x.points) from private.clan_match_contributions x where x.challenge_id=c.id and x.clan_id=v_clan_id),0),'opponent_score',coalesce((select sum(x.points) from private.clan_match_contributions x where x.challenge_id=c.id and x.clan_id<>v_clan_id),0)) order by c.created_at desc),'[]'::jsonb)
 into v_challenges from private.clan_challenges c join private.clans a on a.id=c.challenger_clan_id join private.clans b on b.id=c.opponent_clan_id where v_clan_id is not null and (c.challenger_clan_id=v_clan_id or c.opponent_clan_id=v_clan_id);
 select coalesce(jsonb_agg(jsonb_build_object('clan_id',c.id,'name',c.name,'tag',c.tag,'points',coalesce(s.points,0),'wins',coalesce(s.wins,0),'matches',coalesce(s.matches,0),'members',(select count(*) from private.clan_members m where m.clan_id=c.id and m.left_at is null),'rank',c.row_number) order by coalesce(s.points,0) desc,coalesce(s.wins,0) desc,c.created_at),'[]'::jsonb)
 into v_leaderboard from (select c.*,row_number() over(order by coalesce(s.points,0) desc,coalesce(s.wins,0) desc,c.created_at) as row_number from private.clans c left join private.clan_weekly_stats s on s.clan_id=c.id and s.week_start=v_week where c.archived_at is null) c left join private.clan_weekly_stats s on s.clan_id=c.id and s.week_start=v_week;
 return jsonb_build_object('my_clan',v_clan,'members',v_members,'join_requests',v_requests,'challenges',v_challenges,'leaderboard',v_leaderboard,'week_start',v_week);
end $$;

create or replace function private.search_clans(p_query text default '')
returns jsonb language sql security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'tag',c.tag,'description',c.description,'member_count',(select count(*) from private.clan_members m where m.clan_id=c.id and m.left_at is null),'member_limit',c.member_limit,'is_open',c.is_open,'week_points',coalesce(s.points,0),'requested',exists(select 1 from private.clan_join_requests r where r.clan_id=c.id and r.user_id=auth.uid() and r.status='pending')) order by coalesce(s.points,0) desc,c.created_at desc),'[]'::jsonb)
 from private.clans c left join private.clan_weekly_stats s on s.clan_id=c.id and s.week_start=date_trunc('week',now() at time zone 'Asia/Tehran')::date
 where c.archived_at is null and (p_query is null or p_query='' or c.name ilike '%'||p_query||'%' or c.tag ilike '%'||upper(p_query)||'%')
$$;

create or replace function private.track_clan_ranked_match()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_week date:=date_trunc('week',now() at time zone 'Asia/Tehran')::date; v_p record; v_clan uuid; v_pts integer; v_won boolean; v_ch record;
begin
 if old.status='completed' or new.status<>'completed' or new.is_ranked is not true or new.mode<>'duel' then return new; end if;
 for v_p in select mp.user_id from public.match_players mp where mp.match_id=new.id loop
  select m.clan_id into v_clan from private.clan_members m where m.user_id=v_p.user_id and m.left_at is null limit 1;
  if v_clan is null then continue; end if;
  v_won:=new.winner_user_id=v_p.user_id; v_pts:=case when v_won then 3 else 1 end;
  insert into private.clan_weekly_stats(clan_id,week_start,points,wins,matches) values(v_clan,v_week,v_pts,case when v_won then 1 else 0 end,1)
  on conflict(clan_id,week_start) do update set points=private.clan_weekly_stats.points+excluded.points,wins=private.clan_weekly_stats.wins+excluded.wins,matches=private.clan_weekly_stats.matches+1,updated_at=now();
  for v_ch in select * from private.clan_challenges c where c.status='active' and now() between c.starts_at and c.ends_at and (c.challenger_clan_id=v_clan or c.opponent_clan_id=v_clan) loop
   insert into private.clan_match_contributions(match_id,clan_id,user_id,challenge_id,points,won) values(new.id,v_clan,v_p.user_id,v_ch.id,v_pts,v_won) on conflict do nothing;
  end loop;
 end loop;
 return new;
end $$;
drop trigger if exists track_clan_ranked_match on public.matches;
create trigger track_clan_ranked_match after update of status on public.matches for each row execute function private.track_clan_ranked_match();

create or replace function public.create_clan(p_name text,p_tag text,p_description text default '',p_is_open boolean default true) returns jsonb language sql security definer set search_path='' as $$ select private.create_clan(p_name,p_tag,p_description,p_is_open) $$;
create or replace function public.request_clan_join(p_clan_id uuid) returns jsonb language sql security definer set search_path='' as $$ select private.request_clan_join(p_clan_id) $$;
create or replace function public.review_clan_join_request(p_request_id uuid,p_approve boolean) returns jsonb language sql security definer set search_path='' as $$ select private.review_clan_join_request(p_request_id,p_approve) $$;
create or replace function public.leave_clan() returns jsonb language sql security definer set search_path='' as $$ select private.leave_clan() $$;
create or replace function public.transfer_clan_leadership(p_user_id uuid) returns jsonb language sql security definer set search_path='' as $$ select private.transfer_clan_leadership(p_user_id) $$;
create or replace function public.create_clan_challenge(p_opponent_clan_id uuid) returns jsonb language sql security definer set search_path='' as $$ select private.create_clan_challenge(p_opponent_clan_id) $$;
create or replace function public.respond_clan_challenge(p_challenge_id uuid,p_accept boolean) returns jsonb language sql security definer set search_path='' as $$ select private.respond_clan_challenge(p_challenge_id,p_accept) $$;
create or replace function public.update_clan_profile(p_name text,p_description text,p_is_open boolean) returns jsonb language sql security definer set search_path='' as $$ select private.update_clan_profile(p_name,p_description,p_is_open) $$;
create or replace function public.get_clan_hub() returns jsonb language sql security definer set search_path='' as $$ select private.get_clan_hub() $$;
create or replace function public.search_clans(p_query text default '') returns jsonb language sql security definer set search_path='' as $$ select private.search_clans(p_query) $$;
revoke all on function public.create_clan(text,text,text,boolean),public.request_clan_join(uuid),public.review_clan_join_request(uuid,boolean),public.leave_clan(),public.transfer_clan_leadership(uuid),public.create_clan_challenge(uuid),public.respond_clan_challenge(uuid,boolean),public.update_clan_profile(text,text,boolean),public.get_clan_hub(),public.search_clans(text) from public,anon;
grant execute on function public.create_clan(text,text,text,boolean),public.request_clan_join(uuid),public.review_clan_join_request(uuid,boolean),public.leave_clan(),public.transfer_clan_leadership(uuid),public.create_clan_challenge(uuid),public.respond_clan_challenge(uuid,boolean),public.update_clan_profile(text,text,boolean),public.get_clan_hub(),public.search_clans(text) to authenticated;
revoke all on function private.create_clan(text,text,text,boolean),private.request_clan_join(uuid),private.review_clan_join_request(uuid,boolean),private.leave_clan(),private.transfer_clan_leadership(uuid),private.create_clan_challenge(uuid),private.respond_clan_challenge(uuid,boolean),private.update_clan_profile(text,text,boolean),private.get_clan_hub(),private.search_clans(text),private.track_clan_ranked_match() from public,anon,authenticated;
