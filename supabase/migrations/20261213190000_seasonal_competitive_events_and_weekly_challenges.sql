-- Weekly competitive event, ranked-match progress, and idempotent reward claims.
create table if not exists private.competitive_events (
 id uuid primary key default gen_random_uuid(), event_key text not null unique,
 title_fa text not null, description_fa text not null default '',
 starts_at timestamptz not null, ends_at timestamptz not null,
 target_matches integer not null default 5 check(target_matches>=0),
 target_wins integer not null default 3 check(target_wins>=0),
 reward_coins bigint not null default 0 check(reward_coins>=0),
 reward_gems bigint not null default 0 check(reward_gems>=0),
 status text not null default 'scheduled' check(status in ('scheduled','active','finished','cancelled')),
 created_at timestamptz not null default now(), check(ends_at>starts_at)
);
create table if not exists private.competitive_event_entries (
 event_id uuid not null references private.competitive_events(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 matches_played integer not null default 0, wins integer not null default 0,
 correct_answers integer not null default 0, points integer not null default 0,
 joined_at timestamptz not null default now(), completed_at timestamptz, claimed_at timestamptz,
 primary key(event_id,user_id)
);
alter table private.competitive_events enable row level security;
alter table private.competitive_event_entries enable row level security;
revoke all on private.competitive_events,private.competitive_event_entries from public,anon,authenticated;
insert into private.competitive_events(event_key,title_fa,description_fa,starts_at,ends_at,target_matches,target_wins,reward_coins,reward_gems,status)
values('arena_weekly_sprint_20261213','هفته فتح آرنا','در مسابقات رتبه‌دار شرکت کن، پیروز شو و جایزه ویژه این رویداد را به دست بیاور.',now(),now()+interval '7 days',5,3,750,1,'active')
on conflict(event_key) do nothing;

create or replace function private.get_competitive_events()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_result jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
 'id',e.id,'event_key',e.event_key,'title_fa',e.title_fa,'description_fa',e.description_fa,
 'starts_at',e.starts_at,'ends_at',e.ends_at,'status',e.status,'target_matches',e.target_matches,
 'target_wins',e.target_wins,'reward_coins',e.reward_coins,'reward_gems',e.reward_gems,
 'joined',en.user_id is not null,'matches_played',coalesce(en.matches_played,0),
 'wins',coalesce(en.wins,0),'correct_answers',coalesce(en.correct_answers,0),'points',coalesce(en.points,0),
 'completed',en.completed_at is not null,'claimed',en.claimed_at is not null,
 'participants',coalesce(stats.participants,0),'leaderboard',coalesce(board.players,'[]'::jsonb)
 ) order by e.starts_at desc),'[]'::jsonb) into v_result
 from private.competitive_events e
 left join private.competitive_event_entries en on en.event_id=e.id and en.user_id=v_user
 left join lateral(select count(*)::integer participants from private.competitive_event_entries x where x.event_id=e.id) stats on true
 left join lateral(select jsonb_agg(jsonb_build_object('user_id',r.user_id,'display_name',r.display_name,'username',r.username,'points',r.points,'wins',r.wins)
 order by r.points desc,r.wins desc,r.matches_played asc) players from
 (select ee.user_id,p.display_name,p.username,ee.points,ee.wins,ee.matches_played
 from private.competitive_event_entries ee join public.profiles p on p.user_id=ee.user_id
 where ee.event_id=e.id order by ee.points desc,ee.wins desc,ee.matches_played asc limit 10) r) board on true
 where e.status in ('scheduled','active','finished');
 return v_result;
end; $$;

create or replace function private.join_competitive_event(p_event_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_event private.competitive_events%rowtype;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_event from private.competitive_events where id=p_event_id for update;
 if not found or v_event.status<>'active' or now()<v_event.starts_at or now()>=v_event.ends_at then
 raise exception 'Event is not open for joining' using errcode='55000'; end if;
 insert into private.competitive_event_entries(event_id,user_id) values(p_event_id,v_user) on conflict do nothing;
 return jsonb_build_object('success',true,'event_id',p_event_id);
end; $$;

create or replace function private.claim_competitive_event_reward(p_event_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_event private.competitive_events%rowtype; v_entry private.competitive_event_entries%rowtype;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 perform pg_advisory_xact_lock(hashtextextended(v_user::text||':'||p_event_id::text,0));
 select * into v_event from private.competitive_events where id=p_event_id;
 if not found then raise exception 'Event not found' using errcode='P0002'; end if;
 select * into v_entry from private.competitive_event_entries where event_id=p_event_id and user_id=v_user for update;
 if not found or v_entry.completed_at is null then raise exception 'Event objective not completed' using errcode='55000'; end if;
 if v_entry.claimed_at is not null then raise exception 'Reward already claimed' using errcode='23505'; end if;
 update private.competitive_event_entries set claimed_at=now() where event_id=p_event_id and user_id=v_user;
 insert into public.wallets(user_id,coins,gems,updated_at) values(v_user,v_event.reward_coins,v_event.reward_gems,now())
 on conflict(user_id) do update set coins=public.wallets.coins+excluded.coins,gems=public.wallets.gems+excluded.gems,updated_at=now();
 if v_event.reward_coins>0 then insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
 values(v_user,'coins',v_event.reward_coins,'event_reward','competitive_event',p_event_id,'event:'||p_event_id::text||':'||v_user::text||':coins',jsonb_build_object('event_key',v_event.event_key)); end if;
 if v_event.reward_gems>0 then insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
 values(v_user,'gems',v_event.reward_gems,'event_reward','competitive_event',p_event_id,'event:'||p_event_id::text||':'||v_user::text||':gems',jsonb_build_object('event_key',v_event.event_key)); end if;
 return jsonb_build_object('success',true,'coins',v_event.reward_coins,'gems',v_event.reward_gems);
end; $$;

create or replace function private.track_competitive_event_progress()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_player record; v_event record; v_won boolean;
begin
 if old.status='completed' or new.status<>'completed' or not new.is_ranked or new.mode<>'duel' then return new; end if;
 for v_player in select user_id,correct_answers from public.match_players where match_id=new.id loop
  v_won:=new.winner_user_id=v_player.user_id;
  for v_event in select e.* from private.competitive_events e join private.competitive_event_entries en
   on en.event_id=e.id and en.user_id=v_player.user_id
   where e.status='active' and now()>=e.starts_at and now()<e.ends_at and en.completed_at is null loop
   update private.competitive_event_entries set matches_played=matches_played+1,
    wins=wins+(case when v_won then 1 else 0 end),
    correct_answers=correct_answers+coalesce(v_player.correct_answers,0),
    points=points+1+(case when v_won then 2 else 0 end),
    completed_at=case when matches_played+1>=v_event.target_matches and wins+(case when v_won then 1 else 0 end)>=v_event.target_wins then now() else null end
    where event_id=v_event.id and user_id=v_player.user_id;
   if exists(select 1 from private.competitive_event_entries where event_id=v_event.id and user_id=v_player.user_id and completed_at is not null) then
    insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
    values(v_player.user_id,'event_completed','چالش ویژه را کامل کردی!','هدف رویداد هفتگی را انجام دادی. جایزه‌ات آماده دریافت است.',
    jsonb_build_object('event_id',v_event.id,'event_key',v_event.event_key));
   end if;
  end loop;
 end loop;
 return new;
end; $$;
drop trigger if exists track_competitive_event_progress on public.matches;
create trigger track_competitive_event_progress after update of status on public.matches for each row execute function private.track_competitive_event_progress();

revoke all on function private.get_competitive_events() from public,anon,authenticated;
revoke all on function private.join_competitive_event(uuid) from public,anon,authenticated;
revoke all on function private.claim_competitive_event_reward(uuid) from public,anon,authenticated;
revoke all on function private.track_competitive_event_progress() from public,anon,authenticated;
create or replace function public.get_competitive_events() returns jsonb language sql security definer set search_path='' as $$ select private.get_competitive_events(); $$;
create or replace function public.join_competitive_event(p_event_id uuid) returns jsonb language sql security definer set search_path='' as $$ select private.join_competitive_event(p_event_id); $$;
create or replace function public.claim_competitive_event_reward(p_event_id uuid) returns jsonb language sql security definer set search_path='' as $$ select private.claim_competitive_event_reward(p_event_id); $$;
revoke all on function public.get_competitive_events() from public,anon;
revoke all on function public.join_competitive_event(uuid) from public,anon;
revoke all on function public.claim_competitive_event_reward(uuid) from public,anon;
grant execute on function public.get_competitive_events() to authenticated;
grant execute on function public.join_competitive_event(uuid) to authenticated;
grant execute on function public.claim_competitive_event_reward(uuid) to authenticated;
