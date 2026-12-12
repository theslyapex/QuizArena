create or replace function public.report_match_player(p_match_id uuid,p_reported_user_id uuid,p_reason text,p_details text default '')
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
 or not exists(select 1 from public.match_players where match_id=p_match_id and user_id=p_reported_user_id) then
  raise exception 'Both users must be participants in this match' using errcode='42501';
 end if;
 insert into public.user_reports(reporter_id,reported_user_id,match_id,reason,details,status)
 values(v_me,p_reported_user_id,p_match_id,p_reason,left(coalesce(p_details,''),1000),'open') returning id into v_report_id;
 return v_report_id;
exception when unique_violation then raise exception 'You have already reported this player for this match' using errcode='23505';
end; $$;
revoke all on function public.report_match_player(uuid,uuid,text,text) from public,anon;
grant execute on function public.report_match_player(uuid,uuid,text,text) to authenticated;
