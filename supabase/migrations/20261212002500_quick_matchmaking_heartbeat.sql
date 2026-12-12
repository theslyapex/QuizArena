alter table private.quick_matchmaking_queue
  add column if not exists last_seen_at timestamptz not null default clock_timestamp();

create index if not exists quick_matchmaking_recent_waiters_idx
  on private.quick_matchmaking_queue (last_seen_at, queued_at)
  where status='waiting';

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

create or replace function private.get_quick_matchmaking_status()
returns jsonb language plpgsql security definer set search_path = ''
as $function$
declare
  v_me uuid := auth.uid();
  v_entry private.quick_matchmaking_queue%rowtype;
  v_now timestamptz := clock_timestamp();
  v_position bigint;
begin
  if v_me is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  select * into v_entry from private.quick_matchmaking_queue where user_id=v_me for update;
  if not found then return jsonb_build_object('status','not_queued'); end if;
  if v_entry.status='matched' then
    return jsonb_build_object('status','matched','match_id',v_entry.match_id,
      'queued_at',v_entry.queued_at,'matched_at',v_entry.matched_at);
  end if;
  update private.quick_matchmaking_queue set last_seen_at=v_now where user_id=v_me;
  select count(*) into v_position from private.quick_matchmaking_queue q
    where q.status='waiting' and q.last_seen_at >= v_now - interval '30 seconds'
      and (q.queued_at,q.user_id)<=(v_entry.queued_at,v_entry.user_id);
  return jsonb_build_object('status','waiting','queued_at',v_entry.queued_at,
    'wait_seconds',greatest(0,floor(extract(epoch from (v_now-v_entry.queued_at)))::integer),
    'queue_position',v_position);
end;
$function$;
