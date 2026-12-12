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
    select ranked.* from (
      select c.id as clan_id,coalesce(sum(e.points),0)::integer as points,
        rank() over(order by coalesce(sum(e.points),0) desc,c.created_at asc)::integer as rank
      from private.clans c left join private.clan_reputation_events e on e.clan_id=c.id
      where c.archived_at is null group by c.id,c.created_at
    ) ranked where ranked.clan_id=any(coalesce(p_clan_ids,'{}'::uuid[]))
  ) r;
  return v_result;
end $$;