-- Mission, achievement and daily-login progression for Quiz Arena.
alter table public.missions
  add column if not exists event_key text,
  add column if not exists reward_xp bigint not null default 0 check (reward_xp >= 0);
alter table public.user_missions add column if not exists period_start date not null default date '2000-01-01';
alter table public.user_missions drop constraint if exists user_missions_pkey;
alter table public.user_missions add constraint user_missions_pkey primary key (user_id, mission_id, period_start);
create index if not exists user_missions_user_period_idx on public.user_missions(user_id, period_start desc);

create table if not exists private.user_login_streaks (
  user_id uuid primary key references auth.users(id) on delete cascade,
  current_streak integer not null default 0 check (current_streak >= 0),
  best_streak integer not null default 0 check (best_streak >= 0),
  last_claim_date date,
  updated_at timestamptz not null default now()
);
alter table private.user_login_streaks enable row level security;
revoke all on private.user_login_streaks from anon, authenticated;

insert into public.missions
(mission_key,title_fa,description_fa,mission_type,event_key,target_value,reward_coins,reward_gems,reward_xp,is_active)
values
('daily_play_1','یک مسابقه انجام بده','امروز حداقل یک مسابقه را به پایان برسان.','daily','match_played',1,60,0,20,true),
('daily_win_1','طعم پیروزی','امروز در یک مسابقه برنده شو.','daily','match_won',1,100,0,35,true),
('daily_battle_1','نبرد گروهی','امروز در یک نبرد گروهی شرکت کن.','daily','battle_played',1,80,1,25,true),
('weekly_play_5','بازیکن پرتلاش','در طول هفته پنج مسابقه را تمام کن.','weekly','match_played',5,300,2,100,true),
('weekly_win_3','قهرمان هفته','در طول هفته سه مسابقه را ببر.','weekly','match_won',3,450,3,150,true),
('achievement_play_50','رقیب باتجربه','در مجموع پنجاه مسابقه را به پایان برسان.','achievement','match_played',50,1000,10,500,true),
('achievement_win_25','استاد رقابت','در مجموع بیست‌وپنج مسابقه را ببر.','achievement','match_won',25,1500,15,750,true)
on conflict (mission_key) do update set
title_fa=excluded.title_fa,description_fa=excluded.description_fa,event_key=excluded.event_key,
target_value=excluded.target_value,reward_coins=excluded.reward_coins,reward_gems=excluded.reward_gems,
reward_xp=excluded.reward_xp,is_active=excluded.is_active;

create or replace function private.mission_period_start(p_type text,p_now timestamptz default now())
returns date language sql immutable set search_path=''
as $$ select case p_type when 'daily' then (p_now at time zone 'Asia/Tehran')::date
when 'weekly' then date_trunc('week',p_now at time zone 'Asia/Tehran')::date
else date '2000-01-01' end; $$;

create or replace function private.get_missions_overview()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_user uuid:=auth.uid();
 v_today date:=(now() at time zone 'Asia/Tehran')::date;
 v_week date:=date_trunc('week',now() at time zone 'Asia/Tehran')::date;
 v_rows jsonb;
 v_streak jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 insert into public.user_missions(user_id,mission_id,period_start)
 select v_user,m.id,case m.mission_type when 'daily' then v_today when 'weekly' then v_week else date '2000-01-01' end
 from public.missions m where m.is_active and m.mission_type in ('daily','weekly','achievement')
 and (m.starts_at is null or m.starts_at<=now()) and (m.ends_at is null or m.ends_at>now())
 on conflict(user_id,mission_id,period_start) do nothing;
 select coalesce(jsonb_agg(jsonb_build_object(
 'mission_id',m.id,'mission_key',m.mission_key,'title',m.title_fa,'description',m.description_fa,
 'type',m.mission_type,'event_key',m.event_key,'target',m.target_value,'progress',um.progress,
 'reward_coins',m.reward_coins,'reward_gems',m.reward_gems,'reward_xp',m.reward_xp,
 'completed_at',um.completed_at,'claimed_at',um.claimed_at,'period_start',um.period_start
 ) order by case m.mission_type when 'daily' then 1 when 'weekly' then 2 else 3 end,m.mission_key),'[]'::jsonb)
 into v_rows from public.user_missions um join public.missions m on m.id=um.mission_id
 where um.user_id=v_user and ((m.mission_type='daily' and um.period_start=v_today)
 or (m.mission_type='weekly' and um.period_start=v_week) or m.mission_type='achievement') and m.is_active;
 select jsonb_build_object('current_streak',coalesce(current_streak,0),'best_streak',coalesce(best_streak,0),
 'last_claim_date',last_claim_date,'claimed_today',last_claim_date=v_today)
 into v_streak from private.user_login_streaks where user_id=v_user;
 if v_streak is null then v_streak:=jsonb_build_object('current_streak',0,'best_streak',0,'last_claim_date',null,'claimed_today',false); end if;
 return jsonb_build_object('missions',v_rows,'daily_login',v_streak,'server_date',v_today);
end; $$;

create or replace function private.claim_mission_reward(p_mission_id uuid,p_period_start date)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_user uuid:=auth.uid(); v_m public.missions%rowtype; v_um public.user_missions%rowtype; v_key text;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_m from public.missions where id=p_mission_id and is_active;
 if not found then raise exception 'Mission not found' using errcode='P0002'; end if;
 if (v_m.mission_type='daily' and p_period_start<>(now() at time zone 'Asia/Tehran')::date)
 or (v_m.mission_type='weekly' and p_period_start<>date_trunc('week',now() at time zone 'Asia/Tehran')::date)
 or (v_m.mission_type='achievement' and p_period_start<>date '2000-01-01')
 then raise exception 'Mission period has expired' using errcode='22023'; end if;
 select * into v_um from public.user_missions where user_id=v_user and mission_id=p_mission_id and period_start=p_period_start for update;
 if not found or v_um.completed_at is null then raise exception 'Mission is not completed' using errcode='55000'; end if;
 if v_um.claimed_at is not null then raise exception 'Mission reward already claimed' using errcode='23505'; end if;
 v_key:='mission:'||v_user::text||':'||p_mission_id::text||':'||p_period_start::text;
 update public.user_missions set claimed_at=now(),updated_at=now()
 where user_id=v_user and mission_id=p_mission_id and period_start=p_period_start;
 update public.wallets set coins=coins+v_m.reward_coins,gems=gems+v_m.reward_gems,updated_at=now() where user_id=v_user;
 if not found then raise exception 'Wallet not found' using errcode='P0002'; end if;
 if v_m.reward_coins>0 then
 insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
 values(v_user,'coins',v_m.reward_coins,'mission_reward','mission',p_mission_id,v_key||':coins',jsonb_build_object('mission_key',v_m.mission_key,'period_start',p_period_start)); end if;
 if v_m.reward_gems>0 then
 insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
 values(v_user,'gems',v_m.reward_gems,'mission_reward','mission',p_mission_id,v_key||':gems',jsonb_build_object('mission_key',v_m.mission_key,'period_start',p_period_start)); end if;
 if v_m.reward_xp>0 then update public.profiles set xp=xp+v_m.reward_xp,updated_at=now() where user_id=v_user; end if;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 values(v_user,'mission_reward','پاداش مأموریت دریافت شد','پاداش «'||v_m.title_fa||'» به حساب تو اضافه شد.',
 jsonb_build_object('mission_id',p_mission_id,'mission_key',v_m.mission_key));
 return jsonb_build_object('success',true,'coins',v_m.reward_coins,'gems',v_m.reward_gems,'xp',v_m.reward_xp);
end; $$;

create or replace function private.claim_daily_login_reward()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_user uuid:=auth.uid(); v_today date:=(now() at time zone 'Asia/Tehran')::date;
 v_streak integer; v_last_date date; v_coins bigint; v_gems bigint;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 insert into private.user_login_streaks(user_id) values(v_user) on conflict do nothing;
 select current_streak,last_claim_date into v_streak,v_last_date
 from private.user_login_streaks where user_id=v_user for update;
 if v_last_date=v_today then raise exception 'Daily reward already claimed' using errcode='23505'; end if;
 if v_last_date=v_today-1 then v_streak:=v_streak+1; else v_streak:=1; end if;
 v_coins:=50+((v_streak-1)%7)*10;
 v_gems:=case when v_streak%7=0 then 1 else 0 end;
 update private.user_login_streaks set current_streak=v_streak,best_streak=greatest(best_streak,v_streak),
 last_claim_date=v_today,updated_at=now() where user_id=v_user;
 update public.wallets set coins=coins+v_coins,gems=gems+v_gems,updated_at=now() where user_id=v_user;
 if not found then raise exception 'Wallet not found' using errcode='P0002'; end if;
 insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,idempotency_key,metadata)
 values(v_user,'coins',v_coins,'mission_reward','daily_login','daily-login:'||v_user::text||':'||v_today::text,
 jsonb_build_object('streak',v_streak,'date',v_today));
 if v_gems>0 then
 insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,idempotency_key,metadata)
 values(v_user,'gems',v_gems,'mission_reward','daily_login','daily-login-gems:'||v_user::text||':'||v_today::text,
 jsonb_build_object('streak',v_streak,'date',v_today)); end if;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 values(v_user,'daily_login_reward','پاداش ورود روزانه','پاداش روز '||v_streak::text||' زنجیره ورود دریافت شد.',
 jsonb_build_object('streak',v_streak,'coins',v_coins,'gems',v_gems));
 return jsonb_build_object('success',true,'streak',v_streak,'coins',v_coins,'gems',v_gems);
end; $$;

create or replace function private.track_completed_match_missions()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_player record; v_m record; v_period date; v_increment integer;
begin
 if old.status='completed' or new.status<>'completed' then return new; end if;
 for v_player in select mp.user_id,mp.correct_answers,mp.placement,mp.score
 from public.match_players mp where mp.match_id=new.id loop
  for v_m in select * from public.missions where is_active and mission_type in ('daily','weekly','achievement')
  and event_key in ('match_played','match_won','battle_played','correct_answers')
  and (starts_at is null or starts_at<=now()) and (ends_at is null or ends_at>now()) loop
   v_increment:=case v_m.event_key
    when 'match_played' then 1
    when 'match_won' then case when new.winner_user_id=v_player.user_id or (new.mode='async' and v_player.placement=1) then 1 else 0 end
    when 'battle_played' then case when new.mode='battle' then 1 else 0 end
    when 'correct_answers' then coalesce(v_player.correct_answers,0) else 0 end;
   if v_increment>0 then
    v_period:=case v_m.mission_type when 'daily' then (now() at time zone 'Asia/Tehran')::date
    when 'weekly' then date_trunc('week',now() at time zone 'Asia/Tehran')::date else date '2000-01-01' end;
    insert into public.user_missions(user_id,mission_id,period_start,progress)
    values(v_player.user_id,v_m.id,v_period,least(v_m.target_value,v_increment))
    on conflict(user_id,mission_id,period_start) do update
    set progress=least(v_m.target_value,public.user_missions.progress+excluded.progress),updated_at=now(),
    completed_at=case when public.user_missions.completed_at is not null then public.user_missions.completed_at
    when public.user_missions.progress+excluded.progress>=v_m.target_value then now() else null end;
   end if;
  end loop;
 end loop;
 return new;
end; $$;
drop trigger if exists matches_track_missions on public.matches;
create trigger matches_track_missions after update of status on public.matches
for each row execute function private.track_completed_match_missions();

create or replace function public.get_missions_overview()
returns jsonb language sql security invoker set search_path=''
as $$ select private.get_missions_overview(); $$;
create or replace function public.claim_mission_reward(p_mission_id uuid,p_period_start date)
returns jsonb language sql security invoker set search_path=''
as $$ select private.claim_mission_reward(p_mission_id,p_period_start); $$;
create or replace function public.claim_daily_login_reward()
returns jsonb language sql security invoker set search_path=''
as $$ select private.claim_daily_login_reward(); $$;

revoke all on function private.get_missions_overview() from public,anon,authenticated;
revoke all on function private.claim_mission_reward(uuid,date) from public,anon,authenticated;
revoke all on function private.claim_daily_login_reward() from public,anon,authenticated;
revoke all on function private.mission_period_start(text,timestamptz) from public,anon,authenticated;
revoke all on function private.track_completed_match_missions() from public,anon,authenticated;
revoke all on function public.get_missions_overview() from public,anon;
revoke all on function public.claim_mission_reward(uuid,date) from public,anon;
revoke all on function public.claim_daily_login_reward() from public,anon;
grant execute on function public.get_missions_overview() to authenticated;
grant execute on function public.claim_mission_reward(uuid,date) to authenticated;
grant execute on function public.claim_daily_login_reward() to authenticated;
