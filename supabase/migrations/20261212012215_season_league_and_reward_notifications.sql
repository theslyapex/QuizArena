-- Notify players when their league changes and when seasonal rewards are credited.
create or replace function private.notify_player_league_change()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_promoted boolean;
begin
  if tg_op='INSERT' then return new; end if;
  if new.current_tier is not distinct from old.current_tier then return new; end if;
  v_promoted:=array_position(array['bronze','silver','gold','platinum','diamond'],new.current_tier)
    > array_position(array['bronze','silver','gold','platinum','diamond'],old.current_tier);
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  values(new.user_id,case when v_promoted then 'league_promoted' else 'league_relegated' end,
    case when v_promoted then 'به لیگ بالاتری صعود کردی!' else 'رتبه لیگت تغییر کرد' end,
    case when v_promoted then 'لیگ جدید تو: '||new.current_tier else 'لیگ فعلی تو: '||new.current_tier end,
    jsonb_build_object('season_id',new.last_season_id,'league_tier',new.current_tier));
  return new;
end;
$$;

create or replace function private.notify_season_reward()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_rank integer; v_title text;
begin
  if new.reason<>'season_reward' or new.currency<>'coins' or new.reference_type<>'season' then return new; end if;
  v_rank:=coalesce((new.metadata->>'rank')::integer,0);
  v_title:=case v_rank when 1 then 'قهرمان فصل شدی!' when 2 then 'نایب‌قهرمان فصل شدی!' when 3 then 'روی سکوی فصل قرار گرفتی!' else 'پاداش فصل دریافت شد' end;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  values(new.user_id,'season_reward',v_title,'پاداش تو: '||new.amount::text||' سکه',
    jsonb_build_object('season_id',new.reference_id,'rank',v_rank,'coins',new.amount));
  return new;
end;
$$;

drop trigger if exists player_leagues_notify_change on public.player_leagues;
create trigger player_leagues_notify_change after update of current_tier on public.player_leagues
for each row execute function private.notify_player_league_change();
drop trigger if exists wallet_transactions_notify_season_reward on public.wallet_transactions;
create trigger wallet_transactions_notify_season_reward after insert on public.wallet_transactions
for each row when (new.reason='season_reward' and new.currency='coins')
execute function private.notify_season_reward();
revoke all on function private.notify_player_league_change() from public,anon,authenticated;
revoke all on function private.notify_season_reward() from public,anon,authenticated;
