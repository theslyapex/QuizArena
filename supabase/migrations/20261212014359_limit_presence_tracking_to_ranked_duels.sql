create or replace function private.record_match_presence(p_match_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
declare v_me uuid:=auth.uid(); v_now timestamptz:=clock_timestamp();
 v_match_status text; v_mode text; v_is_ranked boolean; v_gap integer;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select status,mode,is_ranked into v_match_status,v_mode,v_is_ranked from public.matches
 where id=p_match_id and mode in ('duel','battle');
 if not found then raise exception 'Match not found' using errcode='P0002'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me) then
  raise exception 'You are not a participant in this match' using errcode='42501';
 end if;
 if not v_is_ranked or v_mode<>'duel' or v_match_status not in ('countdown','in_progress') then return; end if;
 insert into private.match_player_presence as current_presence(match_id,user_id,last_seen_at) values(p_match_id,v_me,v_now)
 on conflict(match_id,user_id) do update
 set largest_gap_seconds=greatest(current_presence.largest_gap_seconds,greatest(0,floor(extract(epoch from(v_now-current_presence.last_seen_at)))::integer)),
 disconnect_count=current_presence.disconnect_count+case when extract(epoch from(v_now-current_presence.last_seen_at))>=20 then 1 else 0 end,
 last_seen_at=v_now;
 select largest_gap_seconds into v_gap from private.match_player_presence where match_id=p_match_id and user_id=v_me;
 if v_gap>=20 then
  insert into private.match_integrity_events as existing_event(match_id,event_type,severity,subject_user_id,evidence)
  values(p_match_id,'disconnect_or_exit_gap',case when v_gap>=60 then 'medium' else 'low' end,v_me,
   jsonb_build_object('largest_gap_seconds',v_gap,'presence_recovered',true))
  on conflict(match_id,event_type,subject_user_id) do update
   set severity=case when v_gap>=60 then 'medium' else existing_event.severity end,evidence=excluded.evidence;
 end if;
end; $$;
revoke all on function private.record_match_presence(uuid) from public,anon;
grant execute on function private.record_match_presence(uuid) to authenticated;