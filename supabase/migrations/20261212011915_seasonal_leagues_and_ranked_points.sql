-- Seasonal competitive leagues, server-awarded points and automatic season rollover.
alter table public.seasons
  add column if not exists season_number integer,
  add column if not exists description_fa text not null default '',
  add column if not exists finalized_at timestamptz;
create unique index if not exists seasons_season_number_key on public.seasons(season_number) where season_number is not null;
create unique index if not exists seasons_one_active_idx on public.seasons((status)) where status='active';

create table public.season_entries (
  season_id uuid not null references public.seasons(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  league_tier text not null default 'bronze' check(league_tier in ('bronze','silver','gold','platinum','diamond')),
  points integer not null default 0 check(points>=0),
  matches_played integer not null default 0 check(matches_played>=0),
  wins integer not null default 0 check(wins>=0),
  draws integer not null default 0 check(draws>=0),
  losses integer not null default 0 check(losses>=0),
  podiums integer not null default 0 check(podiums>=0),
  total_score bigint not null default 0 check(total_score>=0),
  total_correct integer not null default 0 check(total_correct>=0),
  reward_coins bigint not null default 0 check(reward_coins>=0),
  updated_at timestamptz not null default now(),
  primary key(season_id,user_id)
);
create index season_entries_leaderboard_idx on public.season_entries(season_id,points desc,wins desc,podiums desc,total_score desc);

create table public.player_leagues (
  user_id uuid primary key references auth.users(id) on delete cascade,
  current_tier text not null default 'bronze' check(current_tier in ('bronze','silver','gold','platinum','diamond')),
  peak_tier text not null default 'bronze' check(peak_tier in ('bronze','silver','gold','platinum','diamond')),
  last_season_id uuid references public.seasons(id) on delete set null,
  updated_at timestamptz not null default now()
);
create table public.season_match_awards (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons(id) on delete cascade,
  match_id uuid not null references public.matches(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  points integer not null check(points>=0),
  outcome text not null check(outcome in ('win','draw','loss','first','second','participation')),
  awarded_at timestamptz not null default now(),
  unique(season_id,match_id,user_id)
);
create table public.season_async_awards (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons(id) on delete cascade,
  challenge_id uuid not null references public.async_challenges(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  points integer not null check(points>=0),
  outcome text not null check(outcome in ('win','draw','loss')),
  awarded_at timestamptz not null default now(),
  unique(season_id,challenge_id,user_id)
);
alter table public.async_challenges add column if not exists season_id uuid references public.seasons(id) on delete set null;

alter table public.season_entries enable row level security;
alter table public.player_leagues enable row level security;
alter table public.season_match_awards enable row level security;
alter table public.season_async_awards enable row level security;
revoke all on public.season_entries,public.player_leagues,public.season_match_awards,public.season_async_awards from public,anon,authenticated;

create or replace function private.ensure_current_season()
returns uuid language plpgsql security definer set search_path=''
as $$
declare
  v_now timestamptz:=clock_timestamp();
  v_season public.seasons%rowtype;
  v_next_number integer;
  v_new_id uuid;
begin
  perform pg_catalog.pg_advisory_xact_lock(714202612);
  select * into v_season from public.seasons where status='active' order by starts_at desc limit 1 for update;
  if found and v_season.ends_at<=v_now then
    update public.seasons set status='finished',finalized_at=v_now where id=v_season.id;
    with ranked as (
      select se.user_id,row_number() over(order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc) rn,
        count(*) over() total
      from public.season_entries se where se.season_id=v_season.id and se.matches_played>=5
    ), tiered as (
      select user_id,case
        when rn<=greatest(1,ceil(total*0.05)::integer) then 'diamond'
        when rn<=greatest(1,ceil(total*0.20)::integer) then 'platinum'
        when rn<=greatest(1,ceil(total*0.45)::integer) then 'gold'
        when rn<=greatest(1,ceil(total*0.75)::integer) then 'silver'
        else 'bronze' end as tier
      from ranked where total>=10
    )
    insert into public.player_leagues(user_id,current_tier,peak_tier,last_season_id,updated_at)
    select user_id,tier,tier,v_season.id,v_now from tiered
    on conflict(user_id) do update set
      current_tier=excluded.current_tier,
      peak_tier=case
        when array_position(array['bronze','silver','gold','platinum','diamond'],excluded.current_tier)
          > array_position(array['bronze','silver','gold','platinum','diamond'],public.player_leagues.peak_tier)
        then excluded.current_tier else public.player_leagues.peak_tier end,
      last_season_id=excluded.last_season_id,updated_at=excluded.updated_at;

    with ranked as (
      select se.user_id,row_number() over(order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc) rn
      from public.season_entries se where se.season_id=v_season.id and se.matches_played>0
    ), rewards as (
      select user_id,rn,case rn when 1 then 1000 when 2 then 500 when 3 then 250 else 0 end::bigint coins
      from ranked where rn<=3
    ), inserted as (
      insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
      select user_id,'coins',coins,'season_reward','season',v_season.id,
        'season:'||v_season.id::text||':rank:'||rn::text,
        jsonb_build_object('season_number',v_season.season_number,'rank',rn)
      from rewards where coins>0
      on conflict(idempotency_key) do nothing returning user_id,amount
    )
    update public.wallets w set coins=w.coins+x.amount,updated_at=v_now
    from (select user_id,sum(amount) amount from inserted group by user_id) x where w.user_id=x.user_id;

    update public.season_entries se set reward_coins=case
      when se.user_id=(select user_id from public.season_entries where season_id=v_season.id order by points desc,wins desc,podiums desc,total_score desc,updated_at asc limit 1) then 1000
      when se.user_id=(select user_id from public.season_entries where season_id=v_season.id order by points desc,wins desc,podiums desc,total_score desc,updated_at asc offset 1 limit 1) then 500
      when se.user_id=(select user_id from public.season_entries where season_id=v_season.id order by points desc,wins desc,podiums desc,total_score desc,updated_at asc offset 2 limit 1) then 250
      else 0 end
    where se.season_id=v_season.id;
  end if;

  select * into v_season from public.seasons where status='active' and starts_at<=v_now and ends_at>v_now order by starts_at desc limit 1 for update;
  if found then return v_season.id; end if;
  select * into v_season from public.seasons where status='scheduled' and starts_at<=v_now and ends_at>v_now order by starts_at desc limit 1 for update;
  if found then update public.seasons set status='active' where id=v_season.id; return v_season.id; end if;

  select coalesce(max(season_number),0)+1 into v_next_number from public.seasons;
  insert into public.seasons(season_number,title_fa,description_fa,starts_at,ends_at,status)
  values(v_next_number,'فصل '||v_next_number::text||'، آغاز رقابت','سی روز رقابت برای صعود در لیگ‌های Quiz Arena.',v_now,v_now+interval '30 days','active')
  returning id into v_new_id;
  return v_new_id;
end;
$$;

create or replace function private.assign_match_season()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
  if new.season_id is null and new.mode in ('duel','battle','private') then new.season_id:=private.ensure_current_season(); end if;
  return new;
end;
$$;

create or replace function private.award_completed_match_season_points()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_season public.seasons%rowtype; v_player record; v_points integer; v_outcome text; v_award_id uuid;
begin
  if new.status<>'completed' or old.status='completed' or new.season_id is null then return new; end if;
  perform private.ensure_current_season();
  select * into v_season from public.seasons where id=new.season_id;
  if not found or v_season.status<>'active' or clock_timestamp()<v_season.starts_at or clock_timestamp()>=v_season.ends_at then return new; end if;

  for v_player in select mp.user_id,mp.score,mp.correct_answers,mp.placement from public.match_players mp where mp.match_id=new.id loop
    if new.mode='battle' then
      v_points:=case v_player.placement when 1 then 5 when 2 then 3 else 1 end;
      v_outcome:=case v_player.placement when 1 then 'first' when 2 then 'second' else 'participation' end;
    elsif new.winner_user_id is null then v_points:=1;v_outcome:='draw';
    elsif new.winner_user_id=v_player.user_id then v_points:=3;v_outcome:='win';
    else v_points:=0;v_outcome:='loss'; end if;

    v_award_id:=null;
    insert into public.season_match_awards(season_id,match_id,user_id,points,outcome)
    values(new.season_id,new.id,v_player.user_id,v_points,v_outcome)
    on conflict(season_id,match_id,user_id) do nothing returning id into v_award_id;
    if v_award_id is null then continue; end if;

    insert into public.season_entries(season_id,user_id) values(new.season_id,v_player.user_id) on conflict(season_id,user_id) do nothing;
    update public.season_entries set
      points=points+v_points,matches_played=matches_played+1,
      wins=wins+(case when v_outcome in ('win','first') then 1 else 0 end),
      draws=draws+(case when v_outcome='draw' then 1 else 0 end),
      losses=losses+(case when v_outcome='loss' then 1 else 0 end),
      podiums=podiums+(case when v_outcome in ('first','second') then 1 else 0 end),
      total_score=total_score+v_player.score,total_correct=total_correct+v_player.correct_answers,updated_at=clock_timestamp()
    where season_id=new.season_id and user_id=v_player.user_id;
    insert into public.player_leagues(user_id) values(v_player.user_id) on conflict(user_id) do nothing;
  end loop;
  return new;
end;
$$;

create or replace function private.assign_async_challenge_season()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_season_id uuid; v_end timestamptz;
begin
  if new.season_id is null then v_season_id:=private.ensure_current_season();new.season_id:=v_season_id;
  else v_season_id:=new.season_id; end if;
  select ends_at into v_end from public.seasons where id=v_season_id;
  if v_end is not null then new.expires_at:=least(new.expires_at,v_end); end if;
  return new;
end;
$$;

create or replace function private.award_completed_async_challenge_points()
returns trigger language plpgsql security definer set search_path=''
as $$
declare
  v_season public.seasons%rowtype; v_a public.async_challenge_attempts%rowtype; v_b public.async_challenge_attempts%rowtype;
  v_winner uuid; v_draw boolean; v_user uuid; v_points integer; v_outcome text; v_award_id uuid;
begin
  if new.status<>'completed' or old.status='completed' or new.season_id is null then return new; end if;
  perform private.ensure_current_season();
  select * into v_season from public.seasons where id=new.season_id;
  if not found or v_season.status<>'active' or clock_timestamp()>=v_season.ends_at then return new; end if;
  select * into v_a from public.async_challenge_attempts where challenge_id=new.id and user_id=new.challenger_user_id;
  select * into v_b from public.async_challenge_attempts where challenge_id=new.id and user_id=new.challenged_user_id;
  if v_a.completed_at is null or v_b.completed_at is null then return new; end if;

  v_draw:=v_a.score=v_b.score and v_a.correct_answers=v_b.correct_answers and v_a.total_time_ms=v_b.total_time_ms;
  if not v_draw then
    if v_a.score>v_b.score or (v_a.score=v_b.score and v_a.correct_answers>v_b.correct_answers)
      or (v_a.score=v_b.score and v_a.correct_answers=v_b.correct_answers and v_a.total_time_ms<v_b.total_time_ms)
    then v_winner:=new.challenger_user_id; else v_winner:=new.challenged_user_id; end if;
  end if;

  foreach v_user in array array[new.challenger_user_id,new.challenged_user_id] loop
    if v_draw then v_points:=1;v_outcome:='draw';
    elsif v_user=v_winner then v_points:=3;v_outcome:='win';
    else v_points:=0;v_outcome:='loss'; end if;

    v_award_id:=null;
    insert into public.season_async_awards(season_id,challenge_id,user_id,points,outcome)
    values(new.season_id,new.id,v_user,v_points,v_outcome)
    on conflict(season_id,challenge_id,user_id) do nothing returning id into v_award_id;
    if v_award_id is null then continue; end if;

    insert into public.season_entries(season_id,user_id) values(new.season_id,v_user) on conflict(season_id,user_id) do nothing;
    update public.season_entries set points=points+v_points,matches_played=matches_played+1,
      wins=wins+(case when v_outcome='win' then 1 else 0 end),
      draws=draws+(case when v_outcome='draw' then 1 else 0 end),
      losses=losses+(case when v_outcome='loss' then 1 else 0 end),updated_at=clock_timestamp()
    where season_id=new.season_id and user_id=v_user;
    insert into public.player_leagues(user_id) values(v_user) on conflict(user_id) do nothing;
  end loop;
  return new;
end;
$$;

drop trigger if exists matches_assign_season on public.matches;
create trigger matches_assign_season before insert on public.matches for each row execute function private.assign_match_season();
drop trigger if exists matches_award_season_points on public.matches;
create trigger matches_award_season_points after update of status on public.matches
for each row when (new.status='completed' and old.status is distinct from new.status)
execute function private.award_completed_match_season_points();
drop trigger if exists async_challenges_assign_season on public.async_challenges;
create trigger async_challenges_assign_season before insert on public.async_challenges for each row execute function private.assign_async_challenge_season();
drop trigger if exists async_challenges_award_season_points on public.async_challenges;
create trigger async_challenges_award_season_points after update of status on public.async_challenges
for each row when (new.status='completed' and old.status is distinct from new.status)
execute function private.award_completed_async_challenge_points();

create or replace function private.get_season_overview(p_season_id uuid default null)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
  v_me uuid:=auth.uid(); v_current_id uuid; v_season_id uuid; v_season jsonb; v_my_entry jsonb;
  v_my_league jsonb; v_my_rank integer; v_leaderboard jsonb; v_recent jsonb;
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
  v_current_id:=private.ensure_current_season();v_season_id:=coalesce(p_season_id,v_current_id);
  select to_jsonb(s) into v_season from public.seasons s where s.id=v_season_id;
  if v_season is null then raise exception 'Season not found' using errcode='P0002'; end if;
  select to_jsonb(se) into v_my_entry from public.season_entries se where se.season_id=v_season_id and se.user_id=v_me;
  select rank_no into v_my_rank from (
    select se.user_id,row_number() over(order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc)::integer rank_no
    from public.season_entries se where se.season_id=v_season_id
  ) ranked where user_id=v_me;

  with eligible as (
    select se.user_id,row_number() over(order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc) rn,count(*) over() total
    from public.season_entries se where se.season_id=v_season_id and se.matches_played>=5
  ), tiered as (
    select user_id,case
      when rn<=greatest(1,ceil(total*0.05)::integer) then 'diamond'
      when rn<=greatest(1,ceil(total*0.20)::integer) then 'platinum'
      when rn<=greatest(1,ceil(total*0.45)::integer) then 'gold'
      when rn<=greatest(1,ceil(total*0.75)::integer) then 'silver'
      else 'bronze' end tier
    from eligible where total>=10
  )
  select jsonb_build_object(
    'current_tier',coalesce((select tier from tiered where user_id=v_me),(select pl.current_tier from public.player_leagues pl where pl.user_id=v_me),'bronze'),
    'peak_tier',coalesce((select pl.peak_tier from public.player_leagues pl where pl.user_id=v_me),'bronze'),
    'eligible_for_promotion',exists(select 1 from public.season_entries se where se.season_id=v_season_id and se.user_id=v_me and se.matches_played>=5),
    'eligible_player_count',(select count(*) from eligible)
  ) into v_my_league;

  with eligible as (
    select se.user_id,row_number() over(order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc) rn,count(*) over() total
    from public.season_entries se where se.season_id=v_season_id and se.matches_played>=5
  ), tiered as (
    select user_id,case
      when rn<=greatest(1,ceil(total*0.05)::integer) then 'diamond'
      when rn<=greatest(1,ceil(total*0.20)::integer) then 'platinum'
      when rn<=greatest(1,ceil(total*0.45)::integer) then 'gold'
      when rn<=greatest(1,ceil(total*0.75)::integer) then 'silver'
      else 'bronze' end tier
    from eligible where total>=10
  )
  select jsonb_agg(to_jsonb(x) order by x.rank_no) into v_leaderboard from (
    select row_number() over(order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc)::integer rank_no,
      se.user_id,p.username,p.display_name,p.avatar_path,coalesce(tiered.tier,pl.current_tier,'bronze') league_tier,
      se.points,se.matches_played,se.wins,se.draws,se.losses,se.podiums,se.total_score
    from public.season_entries se join public.profiles p on p.user_id=se.user_id
    left join tiered on tiered.user_id=se.user_id left join public.player_leagues pl on pl.user_id=se.user_id
    where se.season_id=v_season_id
    order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc limit 100
  ) x;

  select jsonb_agg(jsonb_build_object('id',s.id,'season_number',s.season_number,'title_fa',s.title_fa,
    'starts_at',s.starts_at,'ends_at',s.ends_at,'status',s.status) order by s.season_number desc)
  into v_recent from (select * from public.seasons order by season_number desc nulls last limit 5) s;

  return jsonb_build_object('current_season_id',v_current_id,'season',v_season,'my_entry',v_my_entry,
    'my_league',v_my_league,'my_rank',v_my_rank,'leaderboard',coalesce(v_leaderboard,'[]'::jsonb),
    'recent_seasons',coalesce(v_recent,'[]'::jsonb));
end;
$$;

create or replace function public.get_season_overview(p_season_id uuid default null)
returns jsonb language sql set search_path='' as $$ select private.get_season_overview(p_season_id); $$;

revoke all on function private.ensure_current_season() from public,anon,authenticated;
revoke all on function private.assign_match_season() from public,anon,authenticated;
revoke all on function private.award_completed_match_season_points() from public,anon,authenticated;
revoke all on function private.assign_async_challenge_season() from public,anon,authenticated;
revoke all on function private.award_completed_async_challenge_points() from public,anon,authenticated;
revoke all on function private.get_season_overview(uuid) from public,anon,authenticated;
grant execute on function private.ensure_current_season() to authenticated;
grant execute on function private.get_season_overview(uuid) to authenticated;
revoke all on function public.get_season_overview(uuid) from public,anon;
grant execute on function public.get_season_overview(uuid) to authenticated;

insert into public.seasons(season_number,title_fa,description_fa,starts_at,ends_at,status)
select 1,'فصل اول، آغاز رقابت','سی روز رقابت برای صعود در لیگ‌های Quiz Arena.',clock_timestamp(),clock_timestamp()+interval '30 days','active'
where not exists(select 1 from public.seasons where status='active');
