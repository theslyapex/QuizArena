alter table private.match_integrity_events drop constraint if exists match_integrity_events_event_type_check;
alter table private.match_integrity_events add constraint match_integrity_events_event_type_check
 check(event_type in ('repeat_opponent_pair','possible_result_farming','unusually_fast_answers','repeated_timeouts','disconnect_or_exit_gap'));
create table if not exists private.match_player_presence (
 match_id uuid not null references public.matches(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 last_seen_at timestamptz not null default clock_timestamp(),
 largest_gap_seconds integer not null default 0,
 disconnect_count integer not null default 0,
 created_at timestamptz not null default clock_timestamp(),
 primary key(match_id,user_id),check(largest_gap_seconds>=0),check(disconnect_count>=0)
);
alter table private.match_player_presence enable row level security;
revoke all on private.match_player_presence from public,anon,authenticated;
create index if not exists match_player_presence_last_seen_idx on private.match_player_presence(match_id,last_seen_at);
create or replace function private.record_match_presence(p_match_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
declare v_me uuid:=auth.uid(); v_now timestamptz:=clock_timestamp(); v_match_status text; v_gap integer;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select status into v_match_status from public.matches where id=p_match_id and mode in ('duel','battle');
 if not found then raise exception 'Match not found' using errcode='P0002'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me) then raise exception 'You are not a participant in this match' using errcode='42501'; end if;
 if v_match_status not in ('countdown','in_progress') then return; end if;
 insert into private.match_player_presence as current_presence(match_id,user_id,last_seen_at) values(p_match_id,v_me,v_now)
 on conflict(match_id,user_id) do update
 set largest_gap_seconds=greatest(current_presence.largest_gap_seconds,greatest(0,floor(extract(epoch from(v_now-current_presence.last_seen_at)))::integer)),
 disconnect_count=current_presence.disconnect_count+case when extract(epoch from(v_now-current_presence.last_seen_at))>=20 then 1 else 0 end,
 last_seen_at=v_now;
 select largest_gap_seconds into v_gap from private.match_player_presence where match_id=p_match_id and user_id=v_me;
 if v_gap>=20 then
  insert into private.match_integrity_events(match_id,event_type,severity,subject_user_id,evidence)
  values(p_match_id,'disconnect_or_exit_gap',case when v_gap>=60 then 'medium' else 'low' end,v_me,
   jsonb_build_object('largest_gap_seconds',v_gap,'presence_recovered',true))
  on conflict(match_id,event_type,subject_user_id) do nothing;
 end if;
end; $$;
revoke all on function private.record_match_presence(uuid) from public,anon;
grant execute on function private.record_match_presence(uuid) to authenticated;
create or replace function public.match_presence_heartbeat(p_match_id uuid)
returns void language sql security invoker set search_path='' as $$ select private.record_match_presence(p_match_id); $$;
revoke all on function public.match_presence_heartbeat(uuid) from public,anon;
grant execute on function public.match_presence_heartbeat(uuid) to authenticated;
create or replace function private.audit_ranked_presence_gap()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_player record; v_gap integer;
begin
 if old.status='completed' or new.status<>'completed' or not new.is_ranked or new.mode<>'duel' then return new; end if;
 for v_player in select user_id from public.match_players where match_id=new.id loop
  select greatest(0,floor(extract(epoch from(clock_timestamp()-last_seen_at)))::integer) into v_gap
  from private.match_player_presence where match_id=new.id and user_id=v_player.user_id;
  if coalesce(v_gap,0)>=30 then
   insert into private.match_integrity_events(match_id,event_type,severity,subject_user_id,evidence)
   values(new.id,'disconnect_or_exit_gap',case when v_gap>=60 then 'medium' else 'low' end,v_player.user_id,
    jsonb_build_object('last_seen_gap_seconds',v_gap,'presence_recovered',false))
   on conflict(match_id,event_type,subject_user_id) do nothing;
  end if;
 end loop;
 return new;
end; $$;
drop trigger if exists matches_audit_ranked_presence on public.matches;
create trigger matches_audit_ranked_presence after update of status on public.matches
for each row when(new.status='completed' and old.status is distinct from new.status)
execute function private.audit_ranked_presence_gap();
revoke all on function private.audit_ranked_presence_gap() from public,anon,authenticated;