create or replace function private.get_progression_overview()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_xp bigint; v_level integer; v_floor bigint; v_next bigint; v_history jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select xp,level into v_xp,v_level from public.profiles where user_id=v_user;
 if not found then raise exception 'Profile not found' using errcode='P0002'; end if;
 v_level:=private.xp_level_for_total(v_xp);
 v_floor:=private.xp_floor_for_level(v_level);
 v_next:=private.xp_floor_for_level(v_level+1);
 select coalesce(jsonb_agg(jsonb_build_object(
  'amount',amount,'reason',reason,'reference_type',reference_type,
  'level_before',level_before,'level_after',level_after,'created_at',created_at
 ) order by created_at desc),'[]'::jsonb)
 into v_history from (
  select amount,reason,reference_type,level_before,level_after,created_at
  from private.xp_transactions where user_id=v_user order by created_at desc limit 20
 ) recent;
 return jsonb_build_object(
  'total_xp',v_xp,'level',v_level,'level_floor_xp',v_floor,'next_level_xp',v_next,
  'xp_into_level',v_xp-v_floor,'xp_needed',v_next-v_floor,'xp_remaining',greatest(0,v_next-v_xp),
  'progress',least(1::numeric,greatest(0::numeric,(v_xp-v_floor)::numeric/nullif(v_next-v_floor,0))),
  'history',v_history,
  'milestones',jsonb_build_array(
   jsonb_build_object('level',5,'coins',100),jsonb_build_object('level',10,'coins',250),
   jsonb_build_object('level',20,'coins',500),jsonb_build_object('level',30,'coins',800),
   jsonb_build_object('level',50,'coins',1500),jsonb_build_object('level',75,'coins',2500),
   jsonb_build_object('level',100,'coins',5000)
  )
 );
end; $$;
create or replace function public.get_progression_overview()
returns jsonb language sql security invoker set search_path=''
as $$ select private.get_progression_overview(); $$;
revoke all on function public.get_progression_overview() from public,anon;
grant execute on function public.get_progression_overview() to authenticated;
revoke all on function private.get_progression_overview() from public,anon,authenticated;