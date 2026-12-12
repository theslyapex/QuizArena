create or replace function private.review_player_match_appeal(
 p_appeal_id uuid,p_status text,p_decision_notes text default '')
returns void language plpgsql security definer set search_path=''
as $$
declare v_appeal private.player_match_restriction_appeals%rowtype;
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 if p_status not in ('reviewing','accepted','rejected') then raise exception 'Invalid appeal decision' using errcode='22023'; end if;
 if char_length(coalesce(p_decision_notes,''))>2000 then raise exception 'Decision notes are too long' using errcode='22001'; end if;
 select * into v_appeal from private.player_match_restriction_appeals where id=p_appeal_id for update;
 if not found then raise exception 'Appeal not found' using errcode='P0002'; end if;
 if v_appeal.status in ('accepted','rejected') then raise exception 'Appeal has already received a final decision' using errcode='55000'; end if;
 update private.player_match_restriction_appeals set status=p_status,decision_notes=left(coalesce(p_decision_notes,''),2000),
  reviewed_by=auth.uid(),reviewed_at=clock_timestamp() where id=p_appeal_id;
 if p_status='accepted' then
  update private.player_match_restrictions set revoked_at=coalesce(revoked_at,clock_timestamp()),revoked_by=auth.uid()
  where id=v_appeal.restriction_id and user_id=v_appeal.user_id;
 end if;
 if p_status in ('accepted','rejected') then
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  values(v_appeal.user_id,'match_restriction_appeal',
   case when p_status='accepted' then 'درخواست تجدیدنظر پذیرفته شد' else 'نتیجه درخواست تجدیدنظر' end,
   case when p_status='accepted' then 'اعتراض تو پذیرفته شد و محدودیت مسابقات رتبه‌دار لغو شد.'
    else 'درخواست تجدیدنظر بررسی شد. برای مشاهده توضیحات مدیر وارد سوابق انضباطی شو.' end,
   jsonb_build_object('discipline',true,'appeal_id',v_appeal.id));
 end if;
end; $$;
revoke all on function private.review_player_match_appeal(uuid,text,text) from public,anon;
grant execute on function private.review_player_match_appeal(uuid,text,text) to authenticated;