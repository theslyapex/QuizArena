-- FIFO quick matchmaking for server-authoritative 1v1 duels.
create table if not exists private.quick_matchmaking_queue (
  user_id uuid primary key references auth.users(id) on delete cascade,
  status text not null default 'waiting' check (status in ('waiting','matched')),
  match_id uuid references public.matches(id) on delete set null,
  queued_at timestamptz not null default clock_timestamp(),
  matched_at timestamptz,
  created_at timestamptz not null default clock_timestamp(),
  constraint quick_matchmaking_match_state_check
    check ((status = 'waiting' and match_id is null and matched_at is null)
        or (status = 'matched' and match_id is not null and matched_at is not null))
);

create index if not exists quick_matchmaking_waiting_fifo_idx
  on private.quick_matchmaking_queue (queued_at, user_id)
  where status = 'waiting';

revoke all on table private.quick_matchmaking_queue from public, anon, authenticated;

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
  select * into v_existing from private.quick_matchmaking_queue where user_id = v_me for update;
  if found and v_existing.status = 'matched' then
    return jsonb_build_object('status','matched','match_id',v_existing.match_id,
      'queued_at',v_existing.queued_at,'matched_at',v_existing.matched_at);
  end if;

  select * into v_opponent
  from private.quick_matchmaking_queue
  where status = 'waiting' and user_id <> v_me
  order by queued_at asc, user_id asc
  limit 1 for update;

  if found then
    insert into public.matches(mode,status,created_by,question_count)
    values ('duel','waiting',v_me,10) returning id into v_match_id;
    insert into public.match_players(match_id,user_id,seat)
    values (v_match_id,v_opponent.user_id,1),(v_match_id,v_me,2);
    update private.quick_matchmaking_queue
      set status='matched',match_id=v_match_id,matched_at=v_now
      where user_id in (v_opponent.user_id,v_me);
    return jsonb_build_object('status','matched','match_id',v_match_id,
      'queued_at',coalesce(v_existing.queued_at,v_now),'matched_at',v_now);
  end if;

  insert into private.quick_matchmaking_queue(user_id,status,queued_at)
  values(v_me,'waiting',v_now)
  on conflict(user_id) do update set status='waiting',match_id=null,matched_at=null,
    queued_at=case when private.quick_matchmaking_queue.status='waiting'
      then private.quick_matchmaking_queue.queued_at else excluded.queued_at end;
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
  select * into v_entry from private.quick_matchmaking_queue where user_id=v_me;
  if not found then return jsonb_build_object('status','not_queued'); end if;
  if v_entry.status='matched' then
    return jsonb_build_object('status','matched','match_id',v_entry.match_id,
      'queued_at',v_entry.queued_at,'matched_at',v_entry.matched_at);
  end if;
  select count(*) into v_position from private.quick_matchmaking_queue q
    where q.status='waiting' and (q.queued_at,q.user_id)<=(v_entry.queued_at,v_entry.user_id);
  return jsonb_build_object('status','waiting','queued_at',v_entry.queued_at,
    'wait_seconds',greatest(0,floor(extract(epoch from (v_now-v_entry.queued_at)))::integer),
    'queue_position',v_position);
end;
$function$;

create or replace function private.cancel_quick_matchmaking()
returns boolean language plpgsql security definer set search_path = ''
as $function$
declare v_me uuid := auth.uid(); v_deleted integer;
begin
  if v_me is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  delete from private.quick_matchmaking_queue where user_id=v_me and status='waiting';
  get diagnostics v_deleted=row_count;
  return v_deleted=1;
end;
$function$;

create or replace function private.acknowledge_quick_matchmaking()
returns boolean language plpgsql security definer set search_path = ''
as $function$
declare v_me uuid := auth.uid(); v_deleted integer;
begin
  if v_me is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  delete from private.quick_matchmaking_queue where user_id=v_me and status='matched';
  get diagnostics v_deleted=row_count;
  return v_deleted=1;
end;
$function$;

create or replace function public.join_quick_matchmaking()
returns jsonb language sql set search_path = '' as $function$
  select private.join_quick_matchmaking();
$function$;
create or replace function public.get_quick_matchmaking_status()
returns jsonb language sql set search_path = '' as $function$
  select private.get_quick_matchmaking_status();
$function$;
create or replace function public.cancel_quick_matchmaking()
returns boolean language sql set search_path = '' as $function$
  select private.cancel_quick_matchmaking();
$function$;
create or replace function public.acknowledge_quick_matchmaking()
returns boolean language sql set search_path = '' as $function$
  select private.acknowledge_quick_matchmaking();
$function$;

revoke all on function private.join_quick_matchmaking() from public,anon,authenticated;
revoke all on function private.get_quick_matchmaking_status() from public,anon,authenticated;
revoke all on function private.cancel_quick_matchmaking() from public,anon,authenticated;
revoke all on function private.acknowledge_quick_matchmaking() from public,anon,authenticated;
grant execute on function private.join_quick_matchmaking() to authenticated;
grant execute on function private.get_quick_matchmaking_status() to authenticated;
grant execute on function private.cancel_quick_matchmaking() to authenticated;
grant execute on function private.acknowledge_quick_matchmaking() to authenticated;
revoke all on function public.join_quick_matchmaking() from public,anon;
revoke all on function public.get_quick_matchmaking_status() from public,anon;
revoke all on function public.cancel_quick_matchmaking() from public,anon;
revoke all on function public.acknowledge_quick_matchmaking() from public,anon;
grant execute on function public.join_quick_matchmaking() to authenticated;
grant execute on function public.get_quick_matchmaking_status() to authenticated;
grant execute on function public.cancel_quick_matchmaking() to authenticated;
grant execute on function public.acknowledge_quick_matchmaking() to authenticated;
