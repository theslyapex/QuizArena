-- Public, authenticated-only archive of finalized seasonal podiums.
create or replace function private.get_season_champions()
returns jsonb language plpgsql security definer set search_path = ''
as $function$
declare v_user uuid := auth.uid(); v_result jsonb;
begin
  if v_user is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'season_id',s.id,'season_number',s.season_number,'title_fa',s.title_fa,
    'starts_at',s.starts_at,'ends_at',s.ends_at,'finalized_at',s.finalized_at,
    'podium',coalesce(podium.players,'[]'::jsonb),'participant_count',coalesce(stats.participant_count,0)
  ) order by s.season_number desc),'[]'::jsonb) into v_result
  from public.seasons s
  left join lateral (
    select jsonb_agg(jsonb_build_object(
      'rank',r.rank_no,'user_id',r.user_id,'username',r.username,'display_name',r.display_name,
      'avatar_path',r.avatar_path,'points',r.points,'wins',r.wins,'matches_played',r.matches_played,
      'reward_coins',r.reward_coins,
      'honor_title',case r.rank_no when 1 then 'قهرمان فصل' when 2 then 'نایب‌قهرمان فصل' when 3 then 'مدال‌آور فصل' end
    ) order by r.rank_no) as players
    from (
      select row_number() over(order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc)::integer rank_no,
        se.user_id,p.username,p.display_name,p.avatar_path,se.points,se.wins,se.matches_played,se.reward_coins
      from public.season_entries se join public.profiles p on p.user_id=se.user_id
      where se.season_id=s.id and se.matches_played>0
      order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc limit 3
    ) r
  ) podium on true
  left join lateral (
    select count(*)::integer participant_count from public.season_entries se
    where se.season_id=s.id and se.matches_played>0
  ) stats on true
  where s.status='finished';
  return v_result;
end;
$function$;
revoke all on function private.get_season_champions() from public,anon,authenticated;
create or replace function public.get_season_champions()
returns jsonb language sql security definer set search_path=''
as $function$ select private.get_season_champions(); $function$;
revoke all on function public.get_season_champions() from public,anon;
grant execute on function public.get_season_champions() to authenticated;
