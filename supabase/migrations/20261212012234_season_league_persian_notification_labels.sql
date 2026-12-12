-- Use Persian league names in league-change notifications.
create or replace function private.notify_player_league_change()
returns trigger language plpgsql security definer set search_path=''
as $$
declare
  v_promoted boolean;
  v_tier_name text;
begin
  if tg_op='INSERT' then return new; end if;
  if new.current_tier is not distinct from old.current_tier then return new; end if;
  v_promoted:=array_position(array['bronze','silver','gold','platinum','diamond'],new.current_tier)
    > array_position(array['bronze','silver','gold','platinum','diamond'],old.current_tier);
  v_tier_name:=case new.current_tier
    when 'silver' then 'نقره‌ای'
    when 'gold' then 'طلایی'
    when 'platinum' then 'پلاتین'
    when 'diamond' then 'الماس'
    else 'برنز' end;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  values(new.user_id,case when v_promoted then 'league_promoted' else 'league_relegated' end,
    case when v_promoted then 'به لیگ بالاتری صعود کردی!' else 'رتبه لیگت تغییر کرد' end,
    case when v_promoted then 'لیگ جدید تو: '||v_tier_name else 'لیگ فعلی تو: '||v_tier_name end,
    jsonb_build_object('season_id',new.last_season_id,'league_tier',new.current_tier));
  return new;
end;
$$;
