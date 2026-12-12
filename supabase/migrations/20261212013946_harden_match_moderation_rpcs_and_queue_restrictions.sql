-- Moderator actions are SECURITY DEFINER with explicit moderator checks.
create or replace function public.get_match_integrity_overview()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_events jsonb; v_reports jsonb; v_restrictions jsonb;
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 select coalesce(jsonb_agg(to_jsonb(e) order by e.created_at desc),'[]'::jsonb) into v_events
 from (select id,match_id,event_type,severity,subject_user_id,related_user_id,evidence,review_status,review_notes,created_at from private.match_integrity_events where review_status in ('open','reviewing') order by created_at desc limit 100) e;
 select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]'::jsonb) into v_reports
 from (select id,reporter_id,reported_user_id,match_id,reason,details,status,created_at from public.user_reports where status in ('open','reviewing') order by created_at desc limit 100) r;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.ends_at desc),'[]'::jsonb) into v_restrictions
 from (select id,user_id,starts_at,ends_at,reason,created_at from private.player_match_restrictions where revoked_at is null and ends_at>clock_timestamp() order by ends_at desc limit 100) x;
 return jsonb_build_object('events',v_events,'reports',v_reports,'restrictions',v_restrictions);
end; $$;
create or replace function public.set_player_match_restriction(p_user_id uuid,p_duration_hours integer,p_reason text)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_me uuid:=auth.uid(); v_id uuid;
begin
 if v_me is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 if p_duration_hours not between 1 and 720 then raise exception 'Restriction duration must be between 1 and 720 hours' using errcode='22023'; end if;
 if char_length(btrim(coalesce(p_reason,''))) not between 5 and 500 then raise exception 'A reason is required' using errcode='22023'; end if;
 if p_user_id=v_me then raise exception 'Cannot restrict your own account' using errcode='22023'; end if;
 insert into private.player_match_restrictions(user_id,ends_at,reason,created_by)
 values(p_user_id,clock_timestamp()+make_interval(hours=>p_duration_hours),btrim(p_reason),v_me) returning id into v_id;
 return v_id;
end; $$;
create or replace function public.review_match_integrity_event(p_event_id uuid,p_status text,p_notes text default '')
returns void language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 if p_status not in ('reviewing','confirmed','dismissed') then raise exception 'Invalid review status' using errcode='22023'; end if;
 update private.match_integrity_events set review_status=p_status,review_notes=left(coalesce(p_notes,''),1000),reviewed_by=auth.uid(),reviewed_at=clock_timestamp() where id=p_event_id;
 if not found then raise exception 'Integrity event not found' using errcode='P0002'; end if;
end; $$;
create or replace function public.revoke_player_match_restriction(p_restriction_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 update private.player_match_restrictions set revoked_at=clock_timestamp(),revoked_by=auth.uid() where id=p_restriction_id and revoked_at is null;
 if not found then raise exception 'Active restriction not found' using errcode='P0002'; end if;
end; $$;
create or replace function public.review_match_report(p_report_id uuid,p_status text)
returns void language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 if p_status not in ('reviewing','resolved','dismissed') then raise exception 'Invalid report status' using errcode='22023'; end if;
 update public.user_reports set status=p_status where id=p_report_id;
 if not found then raise exception 'Report not found' using errcode='P0002'; end if;
end; $$;
revoke all on function public.get_match_integrity_overview() from public,anon;
revoke all on function public.set_player_match_restriction(uuid,integer,text) from public,anon;
revoke all on function public.review_match_integrity_event(uuid,text,text) from public,anon;
revoke all on function public.revoke_player_match_restriction(uuid) from public,anon;
revoke all on function public.review_match_report(uuid,text) from public,anon;
grant execute on function public.get_match_integrity_overview() to authenticated;
grant execute on function public.set_player_match_restriction(uuid,integer,text) to authenticated;
grant execute on function public.review_match_integrity_event(uuid,text,text) to authenticated;
grant execute on function public.revoke_player_match_restriction(uuid) to authenticated;
grant execute on function public.review_match_report(uuid,text) to authenticated;
drop policy if exists "players can submit reports" on public.user_reports;
create policy "players can submit reports" on public.user_reports for insert to authenticated
with check (reporter_id=auth.uid() and (match_id is null or (reported_user_id is not null
 and exists(select 1 from public.match_players p where p.match_id=user_reports.match_id and p.user_id=auth.uid())
 and exists(select 1 from public.match_players p where p.match_id=user_reports.match_id and p.user_id=user_reports.reported_user_id))));
drop trigger if exists quick_queue_restriction_guard on private.quick_matchmaking_queue;
create trigger quick_queue_restriction_guard before insert or update on private.quick_matchmaking_queue
for each row execute function private.guard_restricted_ranked_queue();
create or replace function private.cancel_queue_for_restricted_player()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 delete from private.quick_matchmaking_queue where user_id=new.user_id and status='waiting';
 return new;
end; $$;
drop trigger if exists cancel_queue_when_restricted on private.player_match_restrictions;
create trigger cancel_queue_when_restricted after insert on private.player_match_restrictions
for each row execute function private.cancel_queue_for_restricted_player();
revoke all on function private.cancel_queue_for_restricted_player() from public,anon,authenticated;
