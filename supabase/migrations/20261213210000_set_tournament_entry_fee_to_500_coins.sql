alter table private.tournaments add column if not exists entry_fee_coins bigint not null default 500;
alter table private.tournaments alter column entry_fee_coins set default 500;
update private.tournaments set entry_fee_coins=500 where entry_fee_coins is null or entry_fee_coins<>500;

create or replace function private.join_tournament(p_tournament_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
 v_user uuid:=auth.uid(); v_t private.tournaments%rowtype; v_count integer; v_rounds integer; v_i integer; v_pair record; v_balance bigint;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tournament_id::text,0));
 select * into v_t from private.tournaments where id=p_tournament_id for update;
 if not found or v_t.status<>'registration' or now()>=v_t.registration_ends_at then raise exception 'Registration is closed' using errcode='55000'; end if;
 if exists(select 1 from private.tournament_entries where tournament_id=p_tournament_id and user_id=v_user) then
  return jsonb_build_object('success',true,'already_joined',true,'entry_fee_coins',v_t.entry_fee_coins);
 end if;
 select count(*) into v_count from private.tournament_entries where tournament_id=p_tournament_id;
 if v_count>=v_t.capacity then raise exception 'Tournament is full' using errcode='23514'; end if;
 insert into public.wallets(user_id,coins,gems,updated_at) values(v_user,0,0,now()) on conflict(user_id) do nothing;
 select coins into v_balance from public.wallets where user_id=v_user for update;
 if coalesce(v_balance,0)<v_t.entry_fee_coins then raise exception 'Insufficient coins. Tournament entry costs % coins.',v_t.entry_fee_coins using errcode='P0001'; end if;
 update public.wallets set coins=coins-v_t.entry_fee_coins,updated_at=now() where user_id=v_user and coins>=v_t.entry_fee_coins returning coins into v_balance;
 if not found then raise exception 'Insufficient coins' using errcode='P0001'; end if;
 insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
 values(v_user,'coins',-v_t.entry_fee_coins,'tournament_entry','tournament',v_t.id,'tournament:'||v_t.id::text||':entry:'||v_user::text,jsonb_build_object('title',v_t.title_fa,'entry_fee_coins',v_t.entry_fee_coins));
 insert into private.tournament_entries(tournament_id,user_id) values(p_tournament_id,v_user);
 select count(*) into v_count from private.tournament_entries where tournament_id=p_tournament_id;
 if v_count=v_t.capacity then
  update private.tournaments set status='in_progress' where id=p_tournament_id;
  v_rounds:=case v_t.capacity when 8 then 3 when 16 then 4 else 5 end;
  for v_i in 1..(v_t.capacity/2) loop insert into private.tournament_bracket_matches(tournament_id,round_number,match_number) values(p_tournament_id,1,v_i); end loop;
  for v_i in 1..(v_t.capacity/4) loop insert into private.tournament_bracket_matches(tournament_id,round_number,match_number) values(p_tournament_id,2,v_i); end loop;
  for v_i in 1..(v_t.capacity/8) loop insert into private.tournament_bracket_matches(tournament_id,round_number,match_number) values(p_tournament_id,3,v_i); end loop;
  if v_rounds>=4 then for v_i in 1..(v_t.capacity/16) loop insert into private.tournament_bracket_matches(tournament_id,4,v_i); end loop; end if;
  if v_rounds=5 then insert into private.tournament_bracket_matches(tournament_id,round_number,match_number) values(p_tournament_id,5,1); end if;
  for v_pair in select row_number() over(order by random())::integer as seed,user_id from private.tournament_entries where tournament_id=p_tournament_id loop
   update private.tournament_entries set seed=v_pair.seed where tournament_id=p_tournament_id and user_id=v_pair.user_id;
  end loop;
  for v_i in 1..(v_t.capacity/2) loop
   update private.tournament_bracket_matches b set player_one_id=(select user_id from private.tournament_entries where tournament_id=p_tournament_id and seed=(v_i*2)-1),player_two_id=(select user_id from private.tournament_entries where tournament_id=p_tournament_id and seed=v_i*2)
   where b.tournament_id=p_tournament_id and b.round_number=1 and b.match_number=v_i;
   perform private.create_tournament_duel(p_tournament_id,1,v_i);
  end loop;
 end if;
 return jsonb_build_object('success',true,'joined',true,'participant_count',v_count,'capacity',v_t.capacity,'bracket_started',v_count=v_t.capacity,'entry_fee_coins',v_t.entry_fee_coins,'remaining_coins',v_balance);
end;
$function$;