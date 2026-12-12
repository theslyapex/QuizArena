insert into public.missions
(mission_key,title_fa,description_fa,mission_type,event_key,target_value,reward_coins,reward_gems,reward_xp,is_active)
values
('daily_practice_session_1','شروع تمرین','امروز یک جلسه تمرین آزاد را کامل کن.','daily','practice_session_completed',1,35,0,15,true),
('daily_practice_correct_10','ذهن آماده','امروز به ده سؤال در تمرین آزاد درست پاسخ بده.','daily','practice_correct_answers',10,50,0,20,true),
('weekly_practice_sessions_5','پشتکار هفتگی','این هفته پنج جلسه تمرین آزاد را کامل کن.','weekly','practice_session_completed',5,220,1,80,true),
('weekly_practice_correct_50','دانش‌پژوه پرتلاش','این هفته پنجاه پاسخ صحیح در تمرین آزاد ثبت کن.','weekly','practice_correct_answers',50,300,2,110,true),
('achievement_practice_sessions_25','تمرین‌دوست','بیست‌وپنج جلسه تمرین آزاد را کامل کن.','achievement','practice_session_completed',25,500,3,220,true),
('achievement_practice_sessions_100','استاد تمرین','صد جلسه تمرین آزاد را کامل کن.','achievement','practice_session_completed',100,1500,8,650,true),
('achievement_practice_correct_500','ذهن درخشان','در تمرین آزاد پانصد پاسخ صحیح ثبت کن.','achievement','practice_correct_answers',500,1200,6,500,true)
on conflict (mission_key) do update set
 title_fa=excluded.title_fa,description_fa=excluded.description_fa,
 mission_type=excluded.mission_type,event_key=excluded.event_key,target_value=excluded.target_value,
 reward_coins=excluded.reward_coins,reward_gems=excluded.reward_gems,reward_xp=excluded.reward_xp,is_active=excluded.is_active;

create or replace function private.track_free_practice_missions()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare v_m record; v_period date; v_increment integer;
begin
  if old.status='completed' or new.status<>'completed' then return new; end if;
  for v_m in select * from public.missions
    where is_active and mission_type in ('daily','weekly','achievement')
      and event_key in ('practice_session_completed','practice_correct_answers')
      and (starts_at is null or starts_at<=now()) and (ends_at is null or ends_at>now())
  loop
    v_increment:=case v_m.event_key
      when 'practice_session_completed' then 1
      when 'practice_correct_answers' then new.correct_answers else 0 end;
    if v_increment>0 then
      v_period:=case v_m.mission_type
        when 'daily' then (now() at time zone 'Asia/Tehran')::date
        when 'weekly' then date_trunc('week',now() at time zone 'Asia/Tehran')::date
        else date '2000-01-01' end;
      insert into public.user_missions(user_id,mission_id,period_start,progress)
      values(new.user_id,v_m.id,v_period,least(v_m.target_value,v_increment))
      on conflict(user_id,mission_id,period_start) do update
      set progress=least(v_m.target_value,public.user_missions.progress+excluded.progress),
        updated_at=now(),
        completed_at=case when public.user_missions.completed_at is not null then public.user_missions.completed_at
          when public.user_missions.progress+excluded.progress>=v_m.target_value then now() else null end;
    end if;
  end loop;
  return new;
end;
$function$;

drop trigger if exists free_practice_track_missions on private.free_practice_sessions;
create trigger free_practice_track_missions after update of status
on private.free_practice_sessions for each row
execute function private.track_free_practice_missions();

revoke all on function private.track_free_practice_missions() from public,anon,authenticated;
