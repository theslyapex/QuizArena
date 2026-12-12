-- Skill-aware ranked matchmaking with a progressively widening rating window.
create index if not exists quick_matchmaking_waiting_heartbeat_idx
  on private.quick_matchmaking_queue(status,last_seen_at,queued_at)
  where status='waiting';
create index if not exists season_entries_skill_lookup_idx
  on public.season_entries(season_id,user_id,points);

create or replace function private.join_quick_matchmaking()
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_me uuid:=auth.uid(); v_existing private.quick_matchmaking_queue%rowtype;
  v_opponent private.quick_matchmaking_queue%rowtype; v_opponent_id uuid;
  v_match_id uuid; v_now timestamptz:=clock_timestamp(); v_season_id uuid;
  v_my_tier text:='bronze'; v_my_points integer:=0; v_my_rating integer:=0;
  v_wait_seconds integer:=0; v_search_range integer:=200;
  v_opponent_rating integer; v_effective_wait integer;
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('quiz_arena_quick_matchmaking',0));
  select * into v_existing from private.quick_matchmaking_queue where user_id=v_me for update;
  if found and v_existing.status='matched' then
    return jsonb_build_object('status','matched','match_id',v_existing.match_id,'queued_at',v_existing.queued_at,'matched_at',v_existing.matched_at);
  end if;
  if found and v_existing.status='waiting' then
    update private.quick_matchmaking_queue set last_seen_at=v_now where user_id=v_me;
  else
    insert into private.quick_matchmaking_queue(user_id,status,queued_at,last_seen_at)
    values(v_me,'waiting',v_now,v_now)
    on conflict(user_id) do update set status='waiting',match_id=null,matched_at=null,queued_at=excluded.queued_at,last_seen_at=excluded.last_seen_at;
    select * into v_existing from private.quick_matchmaking_queue where user_id=v_me;
  end if;
  v_wait_seconds:=greatest(0,floor(extract(epoch from(v_now-v_existing.queued_at)))::integer);
  v_search_range:=least(5000,200+(v_wait_seconds/10)*250);
  v_season_id:=private.ensure_current_season();
  select coalesce(pl.current_tier,'bronze'),coalesce(se.points,0)
  into v_my_tier,v_my_points
  from (select v_me as user_id) me
  left join public.player_leagues pl on pl.user_id=me.user_id
  left join public.season_entries se on se.user_id=me.user_id and se.season_id=v_season_id;
  v_my_rating:=(pg_catalog.array_position(array['bronze','silver','gold','platinum','diamond']::text[],v_my_tier)-1)*1000+least(v_my_points,999);
  select q.user_id,
    (pg_catalog.array_position(array['bronze','silver','gold','platinum','diamond']::text[],coalesce(pl.current_tier,'bronze'))-1)*1000+least(coalesce(se.points,0),999),
    greatest(v_wait_seconds,floor(extract(epoch from(v_now-q.queued_at)))::integer)
  into v_opponent_id,v_opponent_rating,v_effective_wait
  from private.quick_matchmaking_queue q
  left join public.player_leagues pl on pl.user_id=q.user_id
  left join public.season_entries se on se.user_id=q.user_id and se.season_id=v_season_id
  where q.status='waiting' and q.user_id<>v_me and q.last_seen_at>=v_now-interval '30 seconds'
    and abs(((pg_catalog.array_position(array['bronze','silver','gold','platinum','diamond']::text[],coalesce(pl.current_tier,'bronze'))-1)*1000+least(coalesce(se.points,0),999))-v_my_rating)
      <=least(5000,200+(greatest(v_wait_seconds,floor(extract(epoch from(v_now-q.queued_at)))::integer)/10)*250)
  order by abs(((pg_catalog.array_position(array['bronze','silver','gold','platinum','diamond']::text[],coalesce(pl.current_tier,'bronze'))-1)*1000+least(coalesce(se.points,0),999))-v_my_rating),q.queued_at asc,q.user_id asc
  limit 1 for update of q;
  if v_opponent_id is not null then
    select * into v_opponent from private.quick_matchmaking_queue where user_id=v_opponent_id for update;
    insert into public.matches(mode,status,created_by,question_count,is_ranked) values('duel','waiting',v_me,10,true) returning id into v_match_id;
    insert into public.match_players(match_id,user_id,seat) values(v_match_id,v_opponent_id,1),(v_match_id,v_me,2);
    update private.quick_matchmaking_queue set status='matched',match_id=v_match_id,matched_at=v_now where user_id in(v_opponent_id,v_me);
    return jsonb_build_object('status','matched','match_id',v_match_id,'queued_at',v_existing.queued_at,'matched_at',v_now,'skill_range',least(5000,200+(v_effective_wait/10)*250));
  end if;
  return jsonb_build_object('status','waiting','queued_at',v_existing.queued_at,'wait_seconds',v_wait_seconds,
    'queue_position',(select count(*) from private.quick_matchmaking_queue q where q.status='waiting' and q.last_seen_at>=v_now-interval '30 seconds' and (q.queued_at,q.user_id)<=(v_existing.queued_at,v_me)),
    'skill_range',v_search_range,'search_phase',case when v_wait_seconds<30 then 'close' when v_wait_seconds<90 then 'expanded' else 'wide' end,'league_tier',v_my_tier);
end;
$function$;

create or replace function private.get_quick_matchmaking_status()
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_me uuid:=auth.uid(); v_entry private.quick_matchmaking_queue%rowtype;
  v_now timestamptz:=clock_timestamp(); v_position bigint; v_wait_seconds integer;
  v_season_id uuid; v_tier text:='bronze';
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
  select * into v_entry from private.quick_matchmaking_queue where user_id=v_me for update;
  if not found then return jsonb_build_object('status','not_queued'); end if;
  if v_entry.status='matched' then return jsonb_build_object('status','matched','match_id',v_entry.match_id,'queued_at',v_entry.queued_at,'matched_at',v_entry.matched_at); end if;
  update private.quick_matchmaking_queue set last_seen_at=v_now where user_id=v_me;
  v_wait_seconds:=greatest(0,floor(extract(epoch from(v_now-v_entry.queued_at)))::integer);
  select count(*) into v_position from private.quick_matchmaking_queue q where q.status='waiting' and q.last_seen_at>=v_now-interval '30 seconds' and (q.queued_at,q.user_id)<=(v_entry.queued_at,v_me);
  v_season_id:=private.ensure_current_season();
  select coalesce(pl.current_tier,'bronze') into v_tier from (select v_me as user_id) me left join public.player_leagues pl on pl.user_id=me.user_id;
  return jsonb_build_object('status','waiting','queued_at',v_entry.queued_at,'wait_seconds',v_wait_seconds,'queue_position',v_position,
    'skill_range',least(5000,200+(v_wait_seconds/10)*250),'search_phase',case when v_wait_seconds<30 then 'close' when v_wait_seconds<90 then 'expanded' else 'wide' end,'league_tier',v_tier);
end;
$function$;

revoke all on function private.join_quick_matchmaking() from public,anon,authenticated;
revoke all on function private.get_quick_matchmaking_status() from public,anon,authenticated;
grant execute on function private.join_quick_matchmaking() to authenticated;
grant execute on function private.get_quick_matchmaking_status() to authenticated;