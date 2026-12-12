
alter table public.wallet_transactions drop constraint wallet_transactions_reason_check;
alter table public.wallet_transactions add constraint wallet_transactions_reason_check
 check (reason = any (array['match_reward','mission_reward','purchase','admin_adjustment','refund','season_reward','free_practice_reward','event_reward','tournament_reward','clan_championship_reward']));
CREATE OR REPLACE FUNCTION private.award_clan_championship_prizes(p_championship_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_ch private.clan_championships%rowtype; v_rec record; v_coins bigint; v_gems bigint; v_placement integer; v_inserted integer;
begin
 select * into v_ch from private.clan_championships where id=p_championship_id;
 for v_rec in select cm.user_id,cm.clan_id,case when cm.clan_id=v_ch.champion_clan_id then 1 else 2 end as placement
  from private.clan_members cm where cm.left_at is null and cm.clan_id in (v_ch.champion_clan_id,v_ch.runner_up_clan_id)
 loop
  v_placement:=v_rec.placement; v_coins:=case when v_placement=1 then 500 else 200 end; v_gems:=case when v_placement=1 then 1 else 0 end;
  insert into public.wallets(user_id,coins,gems) values(v_rec.user_id,0,0) on conflict(user_id) do nothing;
  insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
  values(v_rec.user_id,'coins',v_coins,'clan_championship_reward','clan_championship',p_championship_id,
   'clan-cup:'||p_championship_id::text||':'||v_rec.user_id::text||':coins',jsonb_build_object('placement',v_placement,'clan_id',v_rec.clan_id))
  on conflict(idempotency_key) do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted=1 then update public.wallets set coins=coins+v_coins,updated_at=now() where user_id=v_rec.user_id; end if;
  if v_gems>0 then
   insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
   values(v_rec.user_id,'gems',v_gems,'clan_championship_reward','clan_championship',p_championship_id,
    'clan-cup:'||p_championship_id::text||':'||v_rec.user_id::text||':gems',jsonb_build_object('placement',v_placement,'clan_id',v_rec.clan_id))
   on conflict(idempotency_key) do nothing;
   get diagnostics v_inserted = row_count;
   if v_inserted=1 then update public.wallets set gems=gems+v_gems,updated_at=now() where user_id=v_rec.user_id; end if;
  end if;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  select v_rec.user_id,'clan_championship_prize',
   case when v_placement=1 then 'قهرمان جام کلن‌ها شدی!' else 'نایب‌قهرمان جام کلن‌ها شدی!' end,
   case when v_placement=1 then '۵۰۰ سکه و ۱ الماس به پاداش قهرمانی تو اضافه شد.' else '۲۰۰ سکه به پاداش نایب‌قهرمانی تو اضافه شد.' end,
   jsonb_build_object('championship_id',p_championship_id,'placement',v_placement)
  where v_inserted=1;
 end loop;
end $function$
;
revoke all on function private.award_clan_championship_prizes(uuid) from public,anon,authenticated;
