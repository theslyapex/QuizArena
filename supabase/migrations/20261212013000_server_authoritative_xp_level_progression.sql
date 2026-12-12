-- Server-authoritative XP, level progression, milestone rewards and history.
create table if not exists private.xp_transactions (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 amount bigint not null check(amount>0), reason text not null,
 reference_type text, reference_id uuid, idempotency_key text not null unique,
 level_before integer not null, level_after integer not null, created_at timestamptz not null default now()
);
create index if not exists xp_transactions_user_created_idx on private.xp_transactions(user_id,created_at desc);
alter table private.xp_transactions enable row level security;
revoke all on private.xp_transactions from public,anon,authenticated;

create or replace function private.xp_level_for_total(p_xp bigint)
returns integer language sql immutable strict set search_path=''
as $$ select greatest(1,floor((sqrt(1::numeric+8::numeric*greatest(p_xp,0)::numeric/100::numeric)-1)/2)::integer+1); $$;
create or replace function private.xp_floor_for_level(p_level integer)
returns bigint language sql immutable strict set search_path=''
as $$ select (100::numeric*greatest(p_level-1,0)::numeric*greatest(p_level,0)::numeric/2)::bigint; $$;

create or replace function private.award_xp(p_user_id uuid,p_amount bigint,p_reason text,p_reference_type text,p_reference_id uuid,p_idempotency_key text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_old_xp bigint; v_new_xp bigint; v_old_level integer; v_new_level integer; v_coins bigint; v_milestone integer;
begin
 if p_user_id is null or p_amount is null or p_amount<=0 or p_amount>1000000
 or p_idempotency_key is null or length(p_idempotency_key)>240 then
  raise exception 'Invalid XP award' using errcode='22023';
 end if;
 perform 1 from public.profiles where user_id=p_user_id for update;
 if not found then raise exception 'Profile not found' using errcode='P0002'; end if;
 select xp,level into v_old_xp,v_old_level from public.profiles where user_id=p_user_id;
 if exists(select 1 from private.xp_transactions where idempotency_key=p_idempotency_key) then
  return jsonb_build_object('success',true,'already_awarded',true,'xp',v_old_xp,'level',v_old_level);
 end if;
 v_new_xp:=v_old_xp+p_amount;
 v_old_level:=private.xp_level_for_total(v_old_xp);
 v_new_level:=private.xp_level_for_total(v_new_xp);
 insert into private.xp_transactions(user_id,amount,reason,reference_type,reference_id,idempotency_key,level_before,level_after)
 values(p_user_id,p_amount,p_reason,p_reference_type,p_reference_id,p_idempotency_key,v_old_level,v_new_level);
 update public.profiles set xp=v_new_xp,level=v_new_level,updated_at=now() where user_id=p_user_id;
 for v_milestone in select unnest(array[5,10,20,30,50,75,100]) loop
  if v_old_level<v_milestone and v_new_level>=v_milestone then
   v_coins:=case v_milestone when 5 then 100 when 10 then 250 when 20 then 500 when 30 then 800 when 50 then 1500 when 75 then 2500 when 100 then 5000 else 0 end;
   update public.wallets set coins=coins+v_coins,updated_at=now() where user_id=p_user_id;
   if v_coins>0 then
    insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,idempotency_key,metadata)
    values(p_user_id,'coins',v_coins,'level_up_reward','level_up','level-reward:'||p_user_id::text||':'||v_milestone::text,jsonb_build_object('level',v_milestone))
    on conflict(idempotency_key) do nothing;
   end if;
   insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
   values(p_user_id,'level_up','ارتقای سطح','تبریک! به سطح '||v_milestone::text||' رسیدی.',jsonb_build_object('level',v_milestone,'coins',v_coins));
  end if;
 end loop;
 if v_new_level>v_old_level and not exists(
  select 1 from unnest(array[5,10,20,30,50,75,100]) m where v_old_level<m and v_new_level>=m
 ) then
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  values(p_user_id,'level_up','ارتقای سطح','سطح جدیدت: '||v_new_level::text,jsonb_build_object('level',v_new_level,'coins',0));
 end if;
 return jsonb_build_object('success',true,'already_awarded',false,'xp_awarded',p_amount,'total_xp',v_new_xp,'level_before',v_old_level,'level',v_new_level,'leveled_up',v_new_level>v_old_level,'level_reward_coins',coalesce(v_coins,0));
end; $$;

create or replace function private.track_match_xp()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_player record; v_award bigint;
begin
 if old.status='completed' or new.status<>'completed' then return new; end if;
 for v_player in select user_id,coalesce(correct_answers,0) correct_answers,placement from public.match_players where match_id=new.id loop
  v_award:=20+(v_player.correct_answers*8)+case when v_player.placement=1 then 25 else 0 end+case when new.mode='battle' then 10 else 0 end;
  perform private.award_xp(v_player.user_id,v_award,'match_completed','match',new.id,'match-xp:'||new.id::text||':'||v_player.user_id::text);
 end loop;
 return new;
end; $$;
revoke all on function private.track_match_xp() from public,anon,authenticated;
drop trigger if exists matches_award_xp on public.matches;
create trigger matches_award_xp after update of status on public.matches for each row execute function private.track_match_xp();

create or replace function private.claim_mission_reward(p_mission_id uuid,p_period_start date)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_m public.missions%rowtype; v_um public.user_missions%rowtype; v_key text; v_xp_result jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_m from public.missions where id=p_mission_id and is_active;
 if not found then raise exception 'Mission not found' using errcode='P0002'; end if;
 if (v_m.mission_type='daily' and p_period_start<>(now() at time zone 'Asia/Tehran')::date)
 or (v_m.mission_type='weekly' and p_period_start<>date_trunc('week',now() at time zone 'Asia/Tehran')::date)
 or (v_m.mission_type='achievement' and p_period_start<>date '2000-01-01') then
  raise exception 'Mission period has expired' using errcode='22023';
 end if;
 select * into v_um from public.user_missions where user_id=v_user and mission_id=p_mission_id and period_start=p_period_start for update;
 if not found or v_um.completed_at is null then raise exception 'Mission is not completed' using errcode='55000'; end if;
 if v_um.claimed_at is not null then raise exception 'Mission reward already claimed' using errcode='23505'; end if;
 v_key:='mission:'||v_user::text||':'||p_mission_id::text||':'||p_period_start::text;
 update public.user_missions set claimed_at=now(),updated_at=now() where user_id=v_user and mission_id=p_mission_id and period_start=p_period_start;
 update public.wallets set coins=coins+v_m.reward_coins,gems=gems+v_m.reward_gems,updated_at=now() where user_id=v_user;
 if not found then raise exception 'Wallet not found' using errcode='P0002'; end if;
 if v_m.reward_coins>0 then
  insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
  values(v_user,'coins',v_m.reward_coins,'mission_reward','mission',p_mission_id,v_key||':coins',jsonb_build_object('mission_key',v_m.mission_key,'period_start',p_period_start));
 end if;
 if v_m.reward_gems>0 then
  insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
  values(v_user,'gems',v_m.reward_gems,'mission_reward','mission',p_mission_id,v_key||':gems',jsonb_build_object('mission_key',v_m.mission_key,'period_start',p_period_start));
 end if;
 if v_m.reward_xp>0 then v_xp_result:=private.award_xp(v_user,v_m.reward_xp,'mission_completed','mission',p_mission_id,v_key||':xp'); end if;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 values(v_user,'mission_reward','پاداش مأموریت دریافت شد','پاداش «'||v_m.title_fa||'» به حساب تو اضافه شد.',jsonb_build_object('mission_id',p_mission_id,'mission_key',v_m.mission_key));
 return jsonb_build_object('success',true,'coins',v_m.reward_coins,'gems',v_m.reward_gems,'xp',v_m.reward_xp,'progression',coalesce(v_xp_result,'{}'::jsonb));
end; $$;

create or replace function public.get_progression_overview()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_xp bigint; v_level integer; v_floor bigint; v_next bigint; v_history jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select xp,level into v_xp,v_level from public.profiles where user_id=v_user;
 if not found then raise exception 'Profile not found' using errcode='P0002'; end if;
 v_level:=private.xp_level_for_total(v_xp); v_floor:=private.xp_floor_for_level(v_level); v_next:=private.xp_floor_for_level(v_level+1);
 select coalesce(jsonb_agg(jsonb_build_object('amount',amount,'reason',reason,'reference_type',reference_type,'level_before',level_before,'level_after',level_after,'created_at',created_at) order by created_at desc),'[]'::jsonb)
 into v_history from (select amount,reason,reference_type,level_before,level_after,created_at from private.xp_transactions where user_id=v_user order by created_at desc limit 20) recent;
 return jsonb_build_object('total_xp',v_xp,'level',v_level,'level_floor_xp',v_floor,'next_level_xp',v_next,'xp_into_level',v_xp-v_floor,'xp_needed',v_next-v_floor,'xp_remaining',greatest(0,v_next-v_xp),'progress',least(1::numeric,greatest(0::numeric,(v_xp-v_floor)::numeric/nullif(v_next-v_floor,0))),'history',v_history,
 'milestones',jsonb_build_array(jsonb_build_object('level',5,'coins',100),jsonb_build_object('level',10,'coins',250),jsonb_build_object('level',20,'coins',500),jsonb_build_object('level',30,'coins',800),jsonb_build_object('level',50,'coins',1500),jsonb_build_object('level',75,'coins',2500),jsonb_build_object('level',100,'coins',5000)));
end; $$;
revoke all on function private.xp_level_for_total(bigint) from public,anon,authenticated;
revoke all on function private.xp_floor_for_level(integer) from public,anon,authenticated;
revoke all on function private.award_xp(uuid,bigint,text,text,uuid,text) from public,anon,authenticated;
revoke all on function private.claim_mission_reward(uuid,date) from public,anon,authenticated;
revoke all on function public.get_progression_overview() from public,anon;
grant execute on function public.get_progression_overview() to authenticated;
update public.profiles set level=private.xp_level_for_total(xp) where level is distinct from private.xp_level_for_total(xp);
