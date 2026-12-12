create table if not exists private.clan_badge_definitions (
  badge_key text primary key,
  title text not null,
  description text not null,
  icon_key text not null,
  rarity text not null check (rarity in ('common','rare','epic','legendary')),
  metric text not null,
  threshold integer not null check (threshold > 0),
  sort_order integer not null default 0,
  is_active boolean not null default true
);
alter table private.clan_badge_definitions enable row level security;
revoke all on private.clan_badge_definitions from public,anon,authenticated;
insert into private.clan_badge_definitions
(badge_key,title,description,icon_key,rarity,metric,threshold,sort_order)
values
('clan_first_battle','آغاز نبرد','اولین مسابقه رودررو را به پایان برسانید.','sports_kabaddi','common','matches',1,1),
('clan_battle_veterans','کهنه‌سربازان','۲۵ مسابقه تیمی را کامل کنید.','military_tech','rare','matches',25,2),
('clan_battle_legends','افسانه‌های میدان','۱۰۰ مسابقه تیمی را کامل کنید.','shield','epic','matches',100,3),
('clan_first_victory','نخستین فتح','اولین پیروزی تیمی را ثبت کنید.','emoji_events','common','wins',1,4),
('clan_ten_victories','فاتحان میدان','۱۰ پیروزی تیمی کسب کنید.','workspace_premium','rare','wins',10,5),
('clan_fifty_victories','ارتش شکست‌ناپذیر','۵۰ پیروزی تیمی کسب کنید.','military_tech','epic','wins',50,6),
('clan_champion','قهرمان آرنا','برای نخستین بار قهرمان جام کلن‌ها شوید.','crown','legendary','championship_wins',1,7),
('clan_dynasty','سلسله قهرمانان','۳ بار قهرمان جام کلن‌ها شوید.','auto_awesome','legendary','championship_wins',3,8),
('clan_recruiters','اتحاد بزرگ','به ۱۰ عضو فعال برسید.','groups','rare','members',10,9),
('clan_elite_reputation','اعتبار نخبه','به سطح الماسی اعتبار کلن برسید.','diamond','legendary','reputation',1500,10)
on conflict (badge_key) do update set title=excluded.title,description=excluded.description,
icon_key=excluded.icon_key,rarity=excluded.rarity,metric=excluded.metric,
threshold=excluded.threshold,sort_order=excluded.sort_order,is_active=true;
create or replace function private.get_my_clan_badges()
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_user uuid:=auth.uid(); v_clan uuid; v_matches integer:=0; v_wins integer:=0;
v_championship_wins integer:=0; v_members integer:=0; v_reputation integer:=0; v_result jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select cm.clan_id into v_clan from private.clan_members cm
 where cm.user_id=v_user and cm.left_at is null limit 1;
 if v_clan is null then return jsonb_build_object('clan_id',null,'unlocked_count',0,
 'total_count',(select count(*) from private.clan_badge_definitions where is_active),'badges','[]'::jsonb); end if;
 select count(*)::integer into v_matches from private.clan_reputation_events
 where clan_id=v_clan and event_type in ('team_win','team_participation','team_draw');
 select count(*)::integer into v_wins from private.clan_reputation_events where clan_id=v_clan and event_type='team_win';
 select count(*)::integer into v_championship_wins from private.clan_reputation_events where clan_id=v_clan and event_type='champion';
 select count(*)::integer into v_members from private.clan_members where clan_id=v_clan and left_at is null;
 select coalesce(sum(points),0)::integer into v_reputation from private.clan_reputation_events where clan_id=v_clan;
 with metrics as (
  select 'matches'::text metric,v_matches value union all select 'wins',v_wins
  union all select 'championship_wins',v_championship_wins union all select 'members',v_members
  union all select 'reputation',v_reputation
 ), badge_rows as (
  select d.*,m.value,least(m.value,d.threshold)::integer progress,(m.value>=d.threshold) unlocked
  from private.clan_badge_definitions d join metrics m on m.metric=d.metric where d.is_active
 )
 select jsonb_build_object('clan_id',v_clan,'unlocked_count',count(*) filter(where unlocked),
 'total_count',count(*),'badges',coalesce(jsonb_agg(jsonb_build_object(
 'badge_key',badge_key,'title',title,'description',description,'icon_key',icon_key,
 'rarity',rarity,'threshold',threshold,'progress',progress,'unlocked',unlocked
 ) order by sort_order),'[]'::jsonb)) into v_result from badge_rows;
 return v_result;
end $$;
revoke all on function private.get_my_clan_badges() from public,anon,authenticated;
create or replace function public.get_my_clan_badges()
returns jsonb language sql security definer set search_path = ''
as $$ select private.get_my_clan_badges(); $$;
revoke all on function public.get_my_clan_badges() from public,anon;
grant execute on function public.get_my_clan_badges() to authenticated;