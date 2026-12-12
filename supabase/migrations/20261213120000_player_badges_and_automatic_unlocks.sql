create table if not exists private.badge_definitions (
  id uuid primary key default gen_random_uuid(),
  badge_key text not null unique,
  title_fa text not null,
  description_fa text not null,
  icon_key text not null default 'military_tech',
  rarity text not null default 'common' check (rarity in ('common','rare','epic','legendary')),
  metric_key text not null,
  threshold integer not null check (threshold>0),
  category_id uuid references public.question_categories(id) on delete cascade,
  sort_order integer not null default 100,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists private.user_badges (
  user_id uuid not null references auth.users(id) on delete cascade,
  badge_id uuid not null references private.badge_definitions(id) on delete cascade,
  unlocked_at timestamptz not null default now(),
  source_session_id uuid references private.free_practice_sessions(id) on delete set null,
  primary key(user_id,badge_id)
);
alter table private.badge_definitions enable row level security;
alter table private.user_badges enable row level security;
revoke all on private.badge_definitions,private.user_badges from public,anon,authenticated;

insert into private.badge_definitions
(badge_key,title_fa,description_fa,icon_key,rarity,metric_key,threshold,sort_order)
values
('practice_first','قدم اول','اولین جلسه تمرین آزاد خود را کامل کن.','flag','common','practice_sessions',1,10),
('practice_sessions_10','تمرین‌گر','ده جلسه تمرین آزاد را کامل کن.','fitness','common','practice_sessions',10,20),
('practice_sessions_50','پرتلاش','پنجاه جلسه تمرین آزاد را کامل کن.','workspace_premium','rare','practice_sessions',50,30),
('practice_sessions_100','افسانه تمرین','صد جلسه تمرین آزاد را کامل کن.','emoji_events','epic','practice_sessions',100,40),
('practice_correct_100','دانش‌جو','صد پاسخ صحیح در تمرین آزاد ثبت کن.','school','common','practice_correct',100,50),
('practice_correct_500','ذهن درخشان','پانصد پاسخ صحیح در تمرین آزاد ثبت کن.','psychology','rare','practice_correct',500,60),
('practice_correct_2000','دانش‌نامه زنده','دو هزار پاسخ صحیح در تمرین آزاد ثبت کن.','auto_awesome','legendary','practice_correct',2000,70),
('practice_perfect_10','بی‌نقص','یک جلسه حداقل ده‌سؤالی را بدون اشتباه تمام کن.','military_tech','epic','perfect_session_10',1,80),
('login_streak_7','هفت روز پیوسته','زنجیره ورود روزانه خود را به هفت روز برسان.','local_fire_department','rare','login_best_streak',7,90)
on conflict (badge_key) do update set title_fa=excluded.title_fa,description_fa=excluded.description_fa,
 icon_key=excluded.icon_key,rarity=excluded.rarity,metric_key=excluded.metric_key,
 threshold=excluded.threshold,sort_order=excluded.sort_order,is_active=true;

insert into private.badge_definitions
(badge_key,title_fa,description_fa,icon_key,rarity,metric_key,threshold,category_id,sort_order)
select 'category_mastery_'||c.id::text,'استاد '||c.title_fa,
 'بیست‌وپنج پاسخ صحیح در این دسته‌بندی ثبت کن.','category','rare','category_correct',25,c.id,200+c.sort_order
from public.question_categories c where c.is_active
on conflict (badge_key) do update set title_fa=excluded.title_fa,
 description_fa=excluded.description_fa,category_id=excluded.category_id,is_active=true;

create or replace function private.evaluate_user_badges(p_user_id uuid,p_session_id uuid default null)
returns integer language plpgsql security definer set search_path=''
as $function$
declare b record; v_value bigint; v_unlocked integer:=0;
begin
 if p_user_id is null then return 0; end if;
 for b in select * from private.badge_definitions where is_active loop
  v_value:=0;
  if b.metric_key='practice_sessions' then
   select count(*) into v_value from private.free_practice_sessions s where s.user_id=p_user_id and s.status='completed';
  elsif b.metric_key='practice_correct' then
   select coalesce(sum(s.correct_answers),0) into v_value from private.free_practice_sessions s where s.user_id=p_user_id and s.status='completed';
  elsif b.metric_key='perfect_session_10' then
   select count(*) into v_value from private.free_practice_sessions s where s.user_id=p_user_id and s.status='completed'
    and s.question_count>=10 and s.answered_questions=s.question_count and s.correct_answers=s.question_count;
  elsif b.metric_key='category_correct' then
   select count(*) into v_value from private.free_practice_answers a
    join private.free_practice_sessions s on s.id=a.session_id join public.questions q on q.id=a.question_id
    where s.user_id=p_user_id and s.status='completed' and a.is_correct and q.category_id=b.category_id;
  elsif b.metric_key='login_best_streak' then
   select coalesce(best_streak,0) into v_value from private.user_login_streaks where user_id=p_user_id;
  end if;
  if v_value>=b.threshold then
   insert into private.user_badges(user_id,badge_id,source_session_id)
   values(p_user_id,b.id,p_session_id) on conflict(user_id,badge_id) do nothing;
   if found then v_unlocked:=v_unlocked+1; end if;
  end if;
 end loop;
 return v_unlocked;
end;
$function$;

create or replace function private.track_free_practice_badges()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
 if old.status='completed' or new.status<>'completed' then return new; end if;
 perform private.evaluate_user_badges(new.user_id,new.id);
 return new;
end;
$function$;
drop trigger if exists free_practice_track_badges on private.free_practice_sessions;
create trigger free_practice_track_badges after update of status on private.free_practice_sessions
for each row execute function private.track_free_practice_badges();

create or replace function private.get_my_badges()
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_user uuid:=auth.uid(); v_rows jsonb; v_unlocked integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 perform private.evaluate_user_badges(v_user,null);
 select coalesce(jsonb_agg(jsonb_build_object(
   'badge_key',b.badge_key,'title',b.title_fa,'description',b.description_fa,
   'icon_key',b.icon_key,'rarity',b.rarity,'threshold',b.threshold,
   'progress',least(b.threshold,case
    when b.metric_key='practice_sessions' then (select count(*) from private.free_practice_sessions s where s.user_id=v_user and s.status='completed')
    when b.metric_key='practice_correct' then (select coalesce(sum(s.correct_answers),0) from private.free_practice_sessions s where s.user_id=v_user and s.status='completed')
    when b.metric_key='perfect_session_10' then (select count(*) from private.free_practice_sessions s where s.user_id=v_user and s.status='completed' and s.question_count>=10 and s.answered_questions=s.question_count and s.correct_answers=s.question_count)
    when b.metric_key='category_correct' then (select count(*) from private.free_practice_answers a join private.free_practice_sessions s on s.id=a.session_id join public.questions q on q.id=a.question_id where s.user_id=v_user and s.status='completed' and a.is_correct and q.category_id=b.category_id)
    when b.metric_key='login_best_streak' then (select coalesce(max(x.best_streak),0) from private.user_login_streaks x where x.user_id=v_user)
    else 0 end),
   'unlocked_at',ub.unlocked_at,'unlocked',ub.badge_id is not null
 ) order by b.sort_order,b.title_fa),'[]'::jsonb) into v_rows
 from private.badge_definitions b left join private.user_badges ub on ub.badge_id=b.id and ub.user_id=v_user
 where b.is_active;
 select count(*) into v_unlocked from private.user_badges where user_id=v_user;
 return jsonb_build_object('badges',v_rows,'unlocked_count',v_unlocked,
   'total_count',(select count(*) from private.badge_definitions where is_active));
end;
$function$;

create or replace function public.get_my_badges()
returns jsonb language sql security invoker set search_path=''
as $$ select private.get_my_badges(); $$;
revoke all on function private.evaluate_user_badges(uuid,uuid) from public,anon,authenticated;
revoke all on function private.track_free_practice_badges() from public,anon,authenticated;
revoke all on function private.get_my_badges() from public,anon,authenticated;
revoke all on function public.get_my_badges() from public,anon;
grant execute on function public.get_my_badges() to authenticated;
