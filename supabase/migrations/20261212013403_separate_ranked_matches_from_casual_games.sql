-- Only explicit ranked matchmaking contributes to seasonal league standings.
alter table public.matches add column if not exists is_ranked boolean not null default false;
create index if not exists matches_ranked_season_idx on public.matches(season_id,created_at desc) where is_ranked=true;

create or replace function private.assign_match_season()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if new.is_ranked and new.mode='duel' and new.season_id is null then
  new.season_id:=private.ensure_current_season();
 elsif not new.is_ranked then new.season_id:=null;
 end if;
 return new;
end; $$;

create or replace function private.award_completed_match_season_points()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_season public.seasons%rowtype; v_player record; v_points integer; v_outcome text; v_award_id uuid;
begin
 if new.status<>'completed' or old.status='completed' or not new.is_ranked or new.mode<>'duel' or new.season_id is null then return new; end if;
 perform private.ensure_current_season();
 select * into v_season from public.seasons where id=new.season_id;
 if not found or v_season.status<>'active' or clock_timestamp()<v_season.starts_at or clock_timestamp()>=v_season.ends_at then return new; end if;
 for v_player in select user_id,score,correct_answers from public.match_players where match_id=new.id loop
  if new.winner_user_id is null then v_points:=1;v_outcome:='draw';
  elsif new.winner_user_id=v_player.user_id then v_points:=3;v_outcome:='win';
  else v_points:=0;v_outcome:='loss'; end if;
  v_award_id:=null;
  insert into public.season_match_awards(season_id,match_id,user_id,points,outcome)
  values(new.season_id,new.id,v_player.user_id,v_points,v_outcome)
  on conflict(season_id,match_id,user_id) do nothing returning id into v_award_id;
  if v_award_id is null then continue; end if;
  insert into public.season_entries(season_id,user_id) values(new.season_id,v_player.user_id)
  on conflict(season_id,user_id) do nothing;
  update public.season_entries set points=points+v_points,matches_played=matches_played+1,
   wins=wins+(case when v_outcome='win' then 1 else 0 end),
   draws=draws+(case when v_outcome='draw' then 1 else 0 end),
   losses=losses+(case when v_outcome='loss' then 1 else 0 end),
   total_score=total_score+v_player.score,total_correct=total_correct+v_player.correct_answers,
   updated_at=clock_timestamp()
  where season_id=new.season_id and user_id=v_player.user_id;
  insert into public.player_leagues(user_id) values(v_player.user_id) on conflict(user_id) do nothing;
 end loop;
 return new;
end; $$;

create or replace function private.join_quick_matchmaking()
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_me uuid:=auth.uid(); v_existing private.quick_matchmaking_queue%rowtype; v_opponent private.quick_matchmaking_queue%rowtype; v_match_id uuid; v_now timestamptz:=clock_timestamp();
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 perform pg_advisory_xact_lock(hashtextextended('quiz_arena_quick_matchmaking',0));
 select * into v_existing from private.quick_matchmaking_queue where user_id=v_me for update;
 if found and v_existing.status='matched' then
  return jsonb_build_object('status','matched','match_id',v_existing.match_id,'queued_at',v_existing.queued_at,'matched_at',v_existing.matched_at);
 end if;
 select * into v_opponent from private.quick_matchmaking_queue where status='waiting' and user_id<>v_me order by queued_at asc,user_id asc limit 1 for update;
 if found then
  insert into public.matches(mode,status,created_by,question_count,is_ranked) values('duel','waiting',v_me,10,true) returning id into v_match_id;
  insert into public.match_players(match_id,user_id,seat) values(v_match_id,v_opponent.user_id,1),(v_match_id,v_me,2);
  update private.quick_matchmaking_queue set status='matched',match_id=v_match_id,matched_at=v_now where user_id in(v_opponent.user_id,v_me);
  return jsonb_build_object('status','matched','match_id',v_match_id,'queued_at',coalesce(v_existing.queued_at,v_now),'matched_at',v_now);
 end if;
 insert into private.quick_matchmaking_queue(user_id,status,queued_at) values(v_me,'waiting',v_now)
 on conflict(user_id) do update set status='waiting',match_id=null,matched_at=null,
 queued_at=case when private.quick_matchmaking_queue.status='waiting' then private.quick_matchmaking_queue.queued_at else excluded.queued_at end;
 select * into v_existing from private.quick_matchmaking_queue where user_id=v_me;
 return jsonb_build_object('status','waiting','queued_at',v_existing.queued_at,'wait_seconds',greatest(0,floor(extract(epoch from(v_now-v_existing.queued_at)))::integer));
end; $function$;

revoke all on function private.assign_match_season() from public,anon,authenticated;
revoke all on function private.award_completed_match_season_points() from public,anon,authenticated;
revoke all on function private.join_quick_matchmaking() from public,anon,authenticated;
grant execute on function private.join_quick_matchmaking() to authenticated;