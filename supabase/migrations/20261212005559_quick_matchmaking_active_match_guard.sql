create or replace function private.join_quick_matchmaking()
returns jsonb language plpgsql security definer set search_path = ''
as $function$
declare
  v_me uuid := auth.uid();
  v_existing private.quick_matchmaking_queue%rowtype;
  v_opponent private.quick_matchmaking_queue%rowtype;
  v_match_id uuid;
  v_now timestamptz := clock_timestamp();
begin
  if v_me is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  perform pg_advisory_xact_lock(hashtextextended('quiz_arena_quick_matchmaking', 0));
  delete from private.quick_matchmaking_queue
    where status='waiting' and last_seen_at < v_now - interval '45 seconds';

  select * into v_existing from private.quick_matchmaking_queue where user_id=v_me for update;
  if found and v_existing.status='matched' then
    return jsonb_build_object('status','matched','match_id',v_existing.match_id,
      'queued_at',v_existing.queued_at,'matched_at',v_existing.matched_at);
  end if;

  if exists (
    select 1 from public.match_players mp
    join public.matches m on m.id=mp.match_id
    where mp.user_id=v_me and m.status in ('waiting','countdown','in_progress')
  ) then
    raise exception 'You already have an active match' using errcode = '55000';
  end if;

  select * into v_opponent from private.quick_matchmaking_queue
  where status='waiting' and user_id<>v_me
    and last_seen_at >= v_now - interval '30 seconds'
  order by queued_at asc,user_id asc limit 1 for update;

  if found then
    insert into public.matches(mode,status,created_by,question_count)
      values('duel','waiting',v_me,10) returning id into v_match_id;
    insert into public.match_players(match_id,user_id,seat)
      values(v_match_id,v_opponent.user_id,1),(v_match_id,v_me,2);
    update private.quick_matchmaking_queue
      set status='matched',match_id=v_match_id,matched_at=v_now,last_seen_at=v_now
      where user_id in (v_opponent.user_id,v_me);
    return jsonb_build_object('status','matched','match_id',v_match_id,
      'queued_at',coalesce(v_existing.queued_at,v_now),'matched_at',v_now);
  end if;

  insert into private.quick_matchmaking_queue(user_id,status,queued_at,last_seen_at)
    values(v_me,'waiting',v_now,v_now)
    on conflict(user_id) do update set status='waiting',match_id=null,matched_at=null,
      queued_at=case when private.quick_matchmaking_queue.status='waiting'
        then private.quick_matchmaking_queue.queued_at else excluded.queued_at end,
      last_seen_at=excluded.last_seen_at;
  select * into v_existing from private.quick_matchmaking_queue where user_id=v_me;
  return jsonb_build_object('status','waiting','queued_at',v_existing.queued_at,
    'wait_seconds',greatest(0,floor(extract(epoch from (v_now-v_existing.queued_at)))::integer));
end;
$function$;
