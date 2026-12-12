-- Persist final league snapshots and expose live league tiers from the current standings.
create or replace function private.snapshot_finished_season_leagues()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
  if new.status<>'finished' or old.status='finished' then return new; end if;
  with ranked as (
    select se.user_id,
      row_number() over(order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc) rn,
      count(*) over() total
    from public.season_entries se where se.season_id=new.id and se.matches_played>=5
  ), tiered as (
    select user_id,case
      when rn<=greatest(1,ceil(total*0.05)::integer) then 'diamond'
      when rn<=greatest(1,ceil(total*0.20)::integer) then 'platinum'
      when rn<=greatest(1,ceil(total*0.45)::integer) then 'gold'
      when rn<=greatest(1,ceil(total*0.75)::integer) then 'silver'
      else 'bronze' end tier
    from ranked where total>=10
  )
  update public.season_entries se set league_tier=tiered.tier
  from tiered where se.season_id=new.id and se.user_id=tiered.user_id;
  return new;
end;
$$;
drop trigger if exists seasons_snapshot_leagues on public.seasons;
create trigger seasons_snapshot_leagues after update of status on public.seasons
for each row when (new.status='finished' and old.status is distinct from new.status)
execute function private.snapshot_finished_season_leagues();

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
revoke all on function private.snapshot_finished_season_leagues() from public,anon,authenticated;
revoke all on function private.get_season_overview(uuid) from public,anon,authenticated;
grant execute on function private.get_season_overview(uuid) to authenticated;
