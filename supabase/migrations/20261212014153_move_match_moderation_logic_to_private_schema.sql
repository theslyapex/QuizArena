-- Exposed PostgREST endpoints stay SECURITY INVOKER. Privileged logic is isolated in private helpers.
create or replace function private.report_match_player(p_match_id uuid,p_reported_user_id uuid,p_reason text,p_details text default '')
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_me uuid:=auth.uid(); v_report_id uuid;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if p_reported_user_id=v_me then raise exception 'You cannot report yourself' using errcode='22023'; end if;
 if p_reason not in ('cheating','abuse','spam','inappropriate_content','other') then raise exception 'Invalid report reason' using errcode='22023'; end if;
 if char_length(coalesce(p_details,''))>1000 then raise exception 'Report details are too long' using errcode='22001'; end if;
 if not exists(select 1 from public.matches where id=p_match_id and status='completed') then raise exception 'Only completed matches can be reported' using errcode='55000'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me)
 or not exists(select 1 from public.match_players where match_id=p_match_id and user_id=p_reported_user_id) then raise exception 'Both users must be participants in this match' using errcode='42501'; end if;
 insert into public.user_reports(reporter_id,reported_user_id,match_id,reason,details,status)
 values(v_me,p_reported_user_id,p_match_id,p_reason,left(coalesce(p_details,''),1000),'open') returning id into v_report_id;
 return v_report_id;
exception when unique_violation then raise exception 'You have already reported this player for this match' using errcode='23505';
end; $$;

create or replace function private.get_match_integrity_overview()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_events jsonb; v_reports jsonb; v_restrictions jsonb;
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 select coalesce(jsonb_agg(to_jsonb(e) order by e.created_at desc),'[]'::jsonb) into v_events from
 (select id,match_id,event_type,severity,subject_user_id,related_user_id,evidence,review_status,review_notes,created_at from private.match_integrity_events where review_status in ('open','reviewing') order by created_at desc limit 100) e;
 select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]'::jsonb) into v_reports from
 (select id,reporter_id,reported_user_id,match_id,reason,details,status,created_at from public.user_reports where status in ('open','reviewing') order by created_at desc limit 100) r;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.ends_at desc),'[]'::jsonb) into v_restrictions from
 (select id,user_id,starts_at,ends_at,reason,created_at from private.player_match_restrictions where revoked_at is null and ends_at>clock_timestamp() order by ends_at desc limit 100) x;
 return jsonb_build_object('events',v_events,'reports',v_reports,'restrictions',v_restrictions);
end; $$;

create or replace function private.set_player_match_restriction(p_user_id uuid,p_duration_hours integer,p_reason text)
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

create or replace function private.review_match_integrity_event(p_event_id uuid,p_status text,p_notes text default '')
returns void language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 if p_status not in ('reviewing','confirmed','dismissed') then raise exception 'Invalid review status' using errcode='22023'; end if;
 update private.match_integrity_events set review_status=p_status,review_notes=left(coalesce(p_notes,''),1000),reviewed_by=auth.uid(),reviewed_at=clock_timestamp() where id=p_event_id;
 if not found then raise exception 'Integrity event not found' using errcode='P0002'; end if;
end; $$;

create or replace function private.review_match_report(p_report_id uuid,p_status text)
returns void language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 if p_status not in ('reviewing','resolved','dismissed') then raise exception 'Invalid report status' using errcode='22023'; end if;
 update public.user_reports set status=p_status where id=p_report_id;
 if not found then raise exception 'Report not found' using errcode='P0002'; end if;
end; $$;

create or replace function private.revoke_player_match_restriction(p_restriction_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 update private.player_match_restrictions set revoked_at=clock_timestamp(),revoked_by=auth.uid() where id=p_restriction_id and revoked_at is null;
 if not found then raise exception 'Active restriction not found' using errcode='P0002'; end if;
end; $$;

create or replace function public.report_match_player(p_match_id uuid,p_reported_user_id uuid,p_reason text,p_details text default '')
returns uuid language sql security invoker set search_path='' as $$ select private.report_match_player(p_match_id,p_reported_user_id,p_reason,p_details); $$;
create or replace function public.get_match_integrity_overview()
returns jsonb language sql security invoker set search_path='' as $$ select private.get_match_integrity_overview(); $$;
create or replace function public.set_player_match_restriction(p_user_id uuid,p_duration_hours integer,p_reason text)
returns uuid language sql security invoker set search_path='' as $$ select private.set_player_match_restriction(p_user_id,p_duration_hours,p_reason); $$;
create or replace function public.review_match_integrity_event(p_event_id uuid,p_status text,p_notes text default '')
returns void language sql security invoker set search_path='' as $$ select private.review_match_integrity_event(p_event_id,p_status,p_notes); $$;
create or replace function public.review_match_report(p_report_id uuid,p_status text)
returns void language sql security invoker set search_path='' as $$ select private.review_match_report(p_report_id,p_status); $$;
create or replace function public.revoke_player_match_restriction(p_restriction_id uuid)
returns void language sql security invoker set search_path='' as $$ select private.revoke_player_match_restriction(p_restriction_id); $$;

revoke all on function public.report_match_player(uuid,uuid,text,text),public.get_match_integrity_overview(),public.set_player_match_restriction(uuid,integer,text),public.review_match_integrity_event(uuid,text,text),public.review_match_report(uuid,text),public.revoke_player_match_restriction(uuid) from public,anon;
grant execute on function public.report_match_player(uuid,uuid,text,text),public.get_match_integrity_overview(),public.set_player_match_restriction(uuid,integer,text),public.review_match_integrity_event(uuid,text,text),public.review_match_report(uuid,text),public.revoke_player_match_restriction(uuid) to authenticated;
revoke all on function private.report_match_player(uuid,uuid,text,text),private.get_match_integrity_overview(),private.set_player_match_restriction(uuid,integer,text),private.review_match_integrity_event(uuid,text,text),private.review_match_report(uuid,text),private.revoke_player_match_restriction(uuid) from public,anon;
grant execute on function private.report_match_player(uuid,uuid,text,text),private.get_match_integrity_overview(),private.set_player_match_restriction(uuid,integer,text),private.review_match_integrity_event(uuid,text,text),private.review_match_report(uuid,text),private.revoke_player_match_restriction(uuid) to authenticated;
