create or replace function private.get_my_match_reward(p_match_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_me uuid := auth.uid();
  v_xp private.xp_transactions%rowtype;
  v_coins bigint := 0;
begin
  if v_me is null then
    raise exception 'Authentication required' using errcode='28000';
  end if;

  if not exists (
    select 1 from public.matches m
    join public.match_players mp on mp.match_id=m.id
    where m.id=p_match_id and m.status='completed' and mp.user_id=v_me
  ) then
    raise exception 'Completed match not found for this player' using errcode='42501';
  end if;

  select * into v_xp
  from private.xp_transactions
  where user_id=v_me
    and reference_type='match'
    and reference_id=p_match_id
    and reason='match_completed'
  order by created_at desc
  limit 1;

  if not found then
    return jsonb_build_object(
      'match_id',p_match_id,'xp_awarded',0,'total_xp',null,
      'level_before',null,'level_after',null,'leveled_up',false,
      'level_up_coins',0
    );
  end if;

  select coalesce(sum(wt.amount),0) into v_coins
  from public.wallet_transactions wt
  where wt.user_id=v_me
    and wt.currency='coins'
    and wt.reason='level_up_reward'
    and wt.reference_type='level_up'
    and wt.created_at between v_xp.created_at - interval '1 second'
                          and v_xp.created_at + interval '1 second'
    and (wt.metadata->>'level') ~ '^[0-9]+$'
    and (wt.metadata->>'level')::integer > v_xp.level_before
    and (wt.metadata->>'level')::integer <= v_xp.level_after;

  return jsonb_build_object(
    'match_id',p_match_id,
    'xp_awarded',v_xp.amount,
    'total_xp',(select p.xp from public.profiles p where p.user_id=v_me),
    'level_before',v_xp.level_before,
    'level_after',v_xp.level_after,
    'leveled_up',v_xp.level_after>v_xp.level_before,
    'level_up_coins',v_coins
  );
end;
$function$;

revoke all on function private.get_my_match_reward(uuid) from public, anon, authenticated;

create or replace function public.get_my_match_reward(p_match_id uuid)
returns jsonb
language sql
security definer
set search_path = ''
as $function$
  select private.get_my_match_reward(p_match_id);
$function$;

revoke all on function public.get_my_match_reward(uuid) from public, anon;
grant execute on function public.get_my_match_reward(uuid) to authenticated;
