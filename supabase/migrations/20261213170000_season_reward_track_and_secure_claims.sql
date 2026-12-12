create table if not exists private.season_reward_claims (
  season_id uuid not null references public.seasons(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  milestone_points integer not null check (milestone_points in (10,25,50,100,200)),
  coins_awarded bigint not null check (coins_awarded >= 0),
  gems_awarded bigint not null check (gems_awarded >= 0),
  claimed_at timestamptz not null default now(),
  primary key (season_id,user_id,milestone_points)
);
alter table private.season_reward_claims enable row level security;
revoke all on private.season_reward_claims from public, anon, authenticated;

create or replace function private.get_season_reward_track(p_season_id uuid default null)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
  v_user uuid:=auth.uid();
  v_season_id uuid;
  v_points integer:=0;
  v_claimed jsonb;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  v_season_id:=coalesce(p_season_id, private.ensure_current_season());
  if not exists(select 1 from public.seasons where id=v_season_id) then
    raise exception 'Season not found' using errcode='P0002';
  end if;
  select coalesce(points,0) into v_points from public.season_entries
    where season_id=v_season_id and user_id=v_user;
  select coalesce(jsonb_object_agg(milestone_points::text,true),'{}'::jsonb)
    into v_claimed from private.season_reward_claims
    where season_id=v_season_id and user_id=v_user;
  return jsonb_build_object(
    'season_id',v_season_id,'points',v_points,
    'milestones',jsonb_build_array(
      jsonb_build_object('points',10,'coins',100,'gems',0),
      jsonb_build_object('points',25,'coins',250,'gems',0),
      jsonb_build_object('points',50,'coins',500,'gems',0),
      jsonb_build_object('points',100,'coins',1000,'gems',0),
      jsonb_build_object('points',200,'coins',2000,'gems',1)
    ),
    'claimed',v_claimed
  );
end;
$$;

create or replace function private.claim_season_reward(p_season_id uuid,p_milestone_points integer)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
  v_user uuid:=auth.uid();
  v_points integer;
  v_coins bigint;
  v_gems bigint;
  v_status text;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if p_milestone_points not in (10,25,50,100,200) then
    raise exception 'Invalid season milestone' using errcode='22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text||':'||p_season_id::text||':'||p_milestone_points::text,0));
  select status into v_status from public.seasons where id=p_season_id;
  if v_status is null then raise exception 'Season not found' using errcode='P0002'; end if;
  select points into v_points from public.season_entries
    where season_id=p_season_id and user_id=v_user for update;
  if coalesce(v_points,0)<p_milestone_points then
    raise exception 'Season points requirement not reached' using errcode='22023';
  end if;
  if exists(select 1 from private.season_reward_claims
    where season_id=p_season_id and user_id=v_user and milestone_points=p_milestone_points) then
    raise exception 'Season reward already claimed' using errcode='23505';
  end if;
  select x.coins,x.gems into v_coins,v_gems
  from (values (10,100::bigint,0::bigint),(25,250::bigint,0::bigint),
    (50,500::bigint,0::bigint),(100,1000::bigint,0::bigint),(200,2000::bigint,1::bigint))
    as x(points,coins,gems) where x.points=p_milestone_points;
  insert into private.season_reward_claims(season_id,user_id,milestone_points,coins_awarded,gems_awarded)
    values(p_season_id,v_user,p_milestone_points,v_coins,v_gems);
  insert into public.wallets(user_id,coins,gems,updated_at)
    values(v_user,v_coins,v_gems,now())
    on conflict(user_id) do update set coins=public.wallets.coins+excluded.coins,
      gems=public.wallets.gems+excluded.gems,updated_at=now();
  if v_coins>0 then
    insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
    values(v_user,'coins',v_coins,'season_reward','season_milestone',p_season_id,
      'season:'||p_season_id::text||':'||v_user::text||':'||p_milestone_points::text||':coins',
      jsonb_build_object('milestone_points',p_milestone_points));
  end if;
  if v_gems>0 then
    insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
    values(v_user,'gems',v_gems,'season_reward','season_milestone',p_season_id,
      'season:'||p_season_id::text||':'||v_user::text||':'||p_milestone_points::text||':gems',
      jsonb_build_object('milestone_points',p_milestone_points));
  end if;
  return jsonb_build_object('success',true,'points',p_milestone_points,'coins',v_coins,'gems',v_gems);
end;
$$;

create or replace function public.get_season_reward_track(p_season_id uuid default null)
returns jsonb language sql security definer set search_path=''
as $$ select private.get_season_reward_track(p_season_id); $$;
create or replace function public.claim_season_reward(p_season_id uuid,p_milestone_points integer)
returns jsonb language sql security definer set search_path=''
as $$ select private.claim_season_reward(p_season_id,p_milestone_points); $$;

revoke all on function private.get_season_reward_track(uuid) from public,anon,authenticated;
revoke all on function private.claim_season_reward(uuid,integer) from public,anon,authenticated;
revoke all on function public.get_season_reward_track(uuid) from public,anon;
revoke all on function public.claim_season_reward(uuid,integer) from public,anon;
grant execute on function public.get_season_reward_track(uuid) to authenticated;
grant execute on function public.claim_season_reward(uuid,integer) to authenticated;
