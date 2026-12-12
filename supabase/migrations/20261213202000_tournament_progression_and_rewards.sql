alter table public.wallet_transactions drop constraint wallet_transactions_reason_check;
alter table public.wallet_transactions add constraint wallet_transactions_reason_check
check (reason = any(array['match_reward','mission_reward','purchase','admin_adjustment','refund','season_reward','free_practice_reward','event_reward','tournament_reward']));
create or replace function private.advance_tournament_bracket()
returns trigger language plpgsql security definer set search_path=''
as $fn$
declare v_b private.tournament_bracket_matches%rowtype; v_t private.tournaments%rowtype;
 v_next_round integer; v_next_match integer; v_slot integer; v_next private.tournament_bracket_matches%rowtype; v_runner uuid;
begin
 if old.status='completed' or new.status<>'completed' then return new; end if;
 select * into v_b from private.tournament_bracket_matches where match_id=new.id for update;
 if not found or v_b.status='completed' then return new; end if;
 if new.winner_user_id is null or new.winner_user_id not in (v_b.player_one_id,v_b.player_two_id) then return new; end if;
 update private.tournament_bracket_matches set winner_user_id=new.winner_user_id,status='completed' where id=v_b.id;
 update private.tournament_entries set eliminated_round=v_b.round_number where tournament_id=v_b.tournament_id
  and user_id in (v_b.player_one_id,v_b.player_two_id) and user_id<>new.winner_user_id;
 select * into v_t from private.tournaments where id=v_b.tournament_id for update;
 if v_b.round_number=(case v_t.capacity when 8 then 3 when 16 then 4 else 5 end) then
  v_runner:=case when new.winner_user_id=v_b.player_one_id then v_b.player_two_id else v_b.player_one_id end;
  update private.tournaments set status='finished',champion_user_id=new.winner_user_id,runner_up_user_id=v_runner where id=v_t.id;
  insert into public.wallets(user_id,coins,gems,updated_at) values(new.winner_user_id,v_t.prize_coins,v_t.prize_gems,now())
   on conflict(user_id) do update set coins=public.wallets.coins+excluded.coins,gems=public.wallets.gems+excluded.gems,updated_at=now();
  if v_t.prize_coins>0 then insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
   values(new.winner_user_id,'coins',v_t.prize_coins,'tournament_reward','tournament',v_t.id,'tournament:'||v_t.id::text||':champion:coins',jsonb_build_object('title',v_t.title_fa)); end if;
  if v_t.prize_gems>0 then insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
   values(new.winner_user_id,'gems',v_t.prize_gems,'tournament_reward','tournament',v_t.id,'tournament:'||v_t.id::text||':champion:gems',jsonb_build_object('title',v_t.title_fa)); end if;
  if v_runner is not null and v_t.finalist_coins>0 then
   insert into public.wallets(user_id,coins,gems,updated_at) values(v_runner,v_t.finalist_coins,0,now())
    on conflict(user_id) do update set coins=public.wallets.coins+excluded.coins,updated_at=now();
   insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
    values(v_runner,'coins',v_t.finalist_coins,'tournament_reward','tournament',v_t.id,'tournament:'||v_t.id::text||':runner-up:coins',jsonb_build_object('title',v_t.title_fa));
  end if;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  values(new.winner_user_id,'tournament_champion','قهرمان تورنمنت شدی!',v_t.title_fa||' را فتح کردی.',jsonb_build_object('tournament_id',v_t.id));
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  values(v_runner,'tournament_finalist','نایب‌قهرمان تورنمنت شدی!',v_t.title_fa||' را تا فینال پیش رفتی.',jsonb_build_object('tournament_id',v_t.id));
  return new;
 end if;
 v_next_round:=v_b.round_number+1; v_next_match:=(v_b.match_number+1)/2;
 v_slot:=case when v_b.match_number%2=1 then 1 else 2 end;
 select * into v_next from private.tournament_bracket_matches where tournament_id=v_b.tournament_id
  and round_number=v_next_round and match_number=v_next_match for update;
 if not found then return new; end if;
 if v_slot=1 then update private.tournament_bracket_matches set player_one_id=new.winner_user_id where id=v_next.id;
 else update private.tournament_bracket_matches set player_two_id=new.winner_user_id where id=v_next.id; end if;
 select * into v_next from private.tournament_bracket_matches where id=v_next.id;
 if v_next.player_one_id is not null and v_next.player_two_id is not null then
  perform private.create_tournament_duel(v_b.tournament_id,v_next_round,v_next_match);
 end if;
 return new;
end;
$fn$;
drop trigger if exists advance_tournament_bracket on public.matches;
create trigger advance_tournament_bracket after update of status on public.matches for each row execute function private.advance_tournament_bracket();
revoke all on function private.advance_tournament_bracket() from public,anon,authenticated;
revoke all on function private.join_tournament(uuid) from public,anon,authenticated;
