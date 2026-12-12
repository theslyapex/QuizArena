insert into public.missions
(mission_key,title_fa,description_fa,mission_type,event_key,target_value,reward_coins,reward_gems,reward_xp,is_active)
values
('daily_async_1','چالش دوستانه','امروز یک چالش غیرهم‌زمان را به پایان برسان.','daily','async_challenge_completed',1,90,1,30,true),
('weekly_async_3','رقابت از راه دور','این هفته سه چالش غیرهم‌زمان را تکمیل کن.','weekly','async_challenge_completed',3,350,3,120,true),
('achievement_async_20','چالش‌گر پیگیر','در مجموع بیست چالش غیرهم‌زمان را تکمیل کن.','achievement','async_challenge_completed',20,1200,12,600,true)
on conflict (mission_key) do update set
 title_fa=excluded.title_fa,description_fa=excluded.description_fa,event_key=excluded.event_key,
 target_value=excluded.target_value,reward_coins=excluded.reward_coins,reward_gems=excluded.reward_gems,
 reward_xp=excluded.reward_xp,is_active=excluded.is_active;

create or replace function private.track_completed_async_challenge_missions()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_user_id uuid; v_m record; v_period date;
begin
 if old.status='completed' or new.status<>'completed' then return new; end if;
 for v_user_id in select unnest(array[new.challenger_user_id,new.challenged_user_id]) loop
  for v_m in select * from public.missions where is_active
   and mission_type in ('daily','weekly','achievement')
   and event_key='async_challenge_completed'
   and (starts_at is null or starts_at<=now()) and (ends_at is null or ends_at>now()) loop
   v_period:=case v_m.mission_type when 'daily' then (now() at time zone 'Asia/Tehran')::date
    when 'weekly' then date_trunc('week',now() at time zone 'Asia/Tehran')::date else date '2000-01-01' end;
   insert into public.user_missions(user_id,mission_id,period_start,progress)
   values(v_user_id,v_m.id,v_period,1)
   on conflict(user_id,mission_id,period_start) do update
   set progress=least(v_m.target_value,public.user_missions.progress+1),updated_at=now(),
   completed_at=case when public.user_missions.completed_at is not null then public.user_missions.completed_at
   when public.user_missions.progress+1>=v_m.target_value then now() else null end;
  end loop;
 end loop;
 return new;
end; $$;
revoke all on function private.track_completed_async_challenge_missions() from public,anon,authenticated;
drop trigger if exists async_challenges_track_missions on public.async_challenges;
create trigger async_challenges_track_missions after update of status on public.async_challenges
for each row execute function private.track_completed_async_challenge_missions();
