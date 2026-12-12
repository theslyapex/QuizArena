create table if not exists private.clan_reputation_events (
  id uuid primary key default gen_random_uuid(),
  clan_id uuid not null references private.clans(id) on delete cascade,
  event_key text not null unique,
  event_type text not null check (event_type in ('team_win','team_participation','team_draw','champion','runner_up')),
  points integer not null check (points > 0),
  source_id uuid not null,
  created_at timestamptz not null default now()
);
create index if not exists clan_reputation_events_clan_idx on private.clan_reputation_events(clan_id, created_at desc);
alter table private.clan_reputation_events enable row level security;
revoke all on private.clan_reputation_events from public, anon, authenticated;

create or replace function private.record_clan_team_reputation()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.clan_a_score is null or new.clan_b_score is null then return new; end if;
  if tg_op = 'UPDATE' and old.clan_a_score is not distinct from new.clan_a_score
     and old.clan_b_score is not distinct from new.clan_b_score
     and old.winner_clan_id is not distinct from new.winner_clan_id then return new; end if;
  if new.winner_clan_id = new.clan_a_id then
    insert into private.clan_reputation_events(clan_id,event_key,event_type,points,source_id)
    values (new.clan_a_id,'clan-team:'||new.match_id::text||':'||new.clan_a_id::text,'team_win',10,new.match_id)
    on conflict(event_key) do nothing;
    insert into private.clan_reputation_events(clan_id,event_key,event_type,points,source_id)
    values (new.clan_b_id,'clan-team:'||new.match_id::text||':'||new.clan_b_id::text,'team_participation',3,new.match_id)
    on conflict(event_key) do nothing;
  elsif new.winner_clan_id = new.clan_b_id then
    insert into private.clan_reputation_events(clan_id,event_key,event_type,points,source_id)
    values (new.clan_a_id,'clan-team:'||new.match_id::text||':'||new.clan_a_id::text,'team_participation',3,new.match_id)
    on conflict(event_key) do nothing;
    insert into private.clan_reputation_events(clan_id,event_key,event_type,points,source_id)
    values (new.clan_b_id,'clan-team:'||new.match_id::text||':'||new.clan_b_id::text,'team_win',10,new.match_id)
    on conflict(event_key) do nothing;
  else
    insert into private.clan_reputation_events(clan_id,event_key,event_type,points,source_id)
    values (new.clan_a_id,'clan-team:'||new.match_id::text||':'||new.clan_a_id::text,'team_draw',5,new.match_id)
    on conflict(event_key) do nothing;
    insert into private.clan_reputation_events(clan_id,event_key,event_type,points,source_id)
    values (new.clan_b_id,'clan-team:'||new.match_id::text||':'||new.clan_b_id::text,'team_draw',5,new.match_id)
    on conflict(event_key) do nothing;
  end if;
  return new;
end $$;
drop trigger if exists clan_team_match_reputation on private.clan_team_matches;
create trigger clan_team_match_reputation after insert or update of clan_a_score,clan_b_score,winner_clan_id
on private.clan_team_matches for each row execute function private.record_clan_team_reputation();

create or replace function private.record_clan_championship_reputation()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into private.clan_reputation_events(clan_id,event_key,event_type,points,source_id)
  values (new.clan_id,'clan-cup:'||new.championship_id::text||':'||new.clan_id::text,
    case when new.placement=1 then 'champion' else 'runner_up' end,
    case when new.placement=1 then 100 else 50 end,new.championship_id)
  on conflict(event_key) do nothing;
  return new;
end $$;
drop trigger if exists clan_championship_reputation on private.clan_championship_honors;
create trigger clan_championship_reputation after insert on private.clan_championship_honors
for each row execute function private.record_clan_championship_reputation();

insert into private.clan_reputation_events(clan_id,event_key,event_type,points,source_id)
select t.clan_a_id,'clan-team:'||t.match_id::text||':'||t.clan_a_id::text,
  case when t.winner_clan_id=t.clan_a_id then 'team_win' when t.winner_clan_id=t.clan_b_id then 'team_participation' else 'team_draw' end,
  case when t.winner_clan_id=t.clan_a_id then 10 when t.winner_clan_id=t.clan_b_id then 3 else 5 end,t.match_id
from private.clan_team_matches t where t.clan_a_score is not null and t.clan_b_score is not null on conflict(event_key) do nothing;
insert into private.clan_reputation_events(clan_id,event_key,event_type,points,source_id)
select t.clan_b_id,'clan-team:'||t.match_id::text||':'||t.clan_b_id::text,
  case when t.winner_clan_id=t.clan_b_id then 'team_win' when t.winner_clan_id=t.clan_a_id then 'team_participation' else 'team_draw' end,
  case when t.winner_clan_id=t.clan_b_id then 10 when t.winner_clan_id=t.clan_a_id then 3 else 5 end,t.match_id
from private.clan_team_matches t where t.clan_a_score is not null and t.clan_b_score is not null on conflict(event_key) do nothing;
insert into private.clan_reputation_events(clan_id,event_key,event_type,points,source_id)
select h.clan_id,'clan-cup:'||h.championship_id::text||':'||h.clan_id::text,
  case when h.placement=1 then 'champion' else 'runner_up' end,
  case when h.placement=1 then 100 else 50 end,h.championship_id
from private.clan_championship_honors h on conflict(event_key) do nothing;

create or replace function private.get_clan_reputation(p_clan_ids uuid[])
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_user uuid:=auth.uid(); v_result jsonb;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if coalesce(array_length(p_clan_ids,1),0)>100 then raise exception 'Too many clan ids'; end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'clan_id',r.clan_id,'reputation_points',r.points,
    'tier',case when r.points>=3000 then 'legendary' when r.points>=1500 then 'diamond' when r.points>=700 then 'platinum' when r.points>=300 then 'gold' when r.points>=100 then 'silver' else 'bronze' end,
    'tier_label',case when r.points>=3000 then 'افسانه‌ای' when r.points>=1500 then 'الماسی' when r.points>=700 then 'پلاتینی' when r.points>=300 then 'طلایی' when r.points>=100 then 'نقره‌ای' else 'برنزی' end,
    'next_tier',case when r.points>=3000 then null when r.points>=1500 then 'legendary' when r.points>=700 then 'diamond' when r.points>=300 then 'platinum' when r.points>=100 then 'gold' else 'silver' end,
    'next_threshold',case when r.points>=3000 then null when r.points>=1500 then 3000 when r.points>=700 then 1500 when r.points>=300 then 700 when r.points>=100 then 300 else 100 end,
    'points_to_next',case when r.points>=3000 then 0 when r.points>=1500 then 3000-r.points when r.points>=700 then 1500-r.points when r.points>=300 then 700-r.points when r.points>=100 then 300-r.points else 100-r.points end,
    'rank',r.rank
  ) order by r.rank),'[]'::jsonb) into v_result
  from (
    select c.id as clan_id,coalesce(sum(e.points),0)::integer as points,
      rank() over(order by coalesce(sum(e.points),0) desc,c.created_at asc)::integer as rank
    from private.clans c left join private.clan_reputation_events e on e.clan_id=c.id
    where c.archived_at is null
    group by c.id,c.created_at
  ) r
  where r.clan_id=any(coalesce(p_clan_ids,'{}'::uuid[]));
  return v_result;
end $$;
revoke all on function private.get_clan_reputation(uuid[]) from public,anon,authenticated;
revoke all on function private.record_clan_team_reputation() from public,anon,authenticated;
revoke all on function private.record_clan_championship_reputation() from public,anon,authenticated;
create or replace function public.get_clan_reputation(p_clan_ids uuid[])
returns jsonb language sql security definer set search_path = ''
as $$ select private.get_clan_reputation(p_clan_ids); $$;
revoke all on function public.get_clan_reputation(uuid[]) from public,anon;
grant execute on function public.get_clan_reputation(uuid[]) to authenticated;
