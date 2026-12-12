create or replace function private.get_quick_matchmaking_status()
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_me uuid:=auth.uid();
  v_entry private.quick_matchmaking_queue%rowtype;
  v_now timestamptz:=clock_timestamp();
  v_position bigint;
  v_wait_seconds integer;
  v_tier text:='bronze';
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
  select * into v_entry from private.quick_matchmaking_queue where user_id=v_me for update;
  if not found then return jsonb_build_object('status','not_queued'); end if;
  if v_entry.status='matched' then
    return jsonb_build_object('status','matched','match_id',v_entry.match_id,
      'queued_at',v_entry.queued_at,'matched_at',v_entry.matched_at);
  end if;
  update private.quick_matchmaking_queue set last_seen_at=v_now where user_id=v_me;
  v_wait_seconds:=greatest(0,floor(extract(epoch from(v_now-v_entry.queued_at)))::integer);
  select count(*) into v_position from private.quick_matchmaking_queue q
  where q.status='waiting' and q.last_seen_at>=v_now-interval '30 seconds'
    and (q.queued_at,q.user_id)<=(v_entry.queued_at,v_me);
  select coalesce(pl.current_tier,'bronze') into v_tier
  from (select v_me as user_id) me left join public.player_leagues pl on pl.user_id=me.user_id;
  return jsonb_build_object('status','waiting','queued_at',v_entry.queued_at,
    'wait_seconds',v_wait_seconds,'queue_position',v_position,
    'skill_range',least(5000,200+(v_wait_seconds/10)*250),
    'search_phase',case when v_wait_seconds<30 then 'close'
      when v_wait_seconds<90 then 'expanded' else 'wide' end,
    'league_tier',v_tier);
end;
$function$;
revoke all on function private.get_quick_matchmaking_status() from public,anon,authenticated;
grant execute on function private.get_quick_matchmaking_status() to authenticated;