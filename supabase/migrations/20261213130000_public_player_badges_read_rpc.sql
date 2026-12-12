create or replace function public.get_public_player_badges(p_user_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_badges jsonb;
begin
 if p_user_id is null then raise exception 'Player id is required' using errcode='22023'; end if;
 if not exists(select 1 from public.profiles p where p.user_id=p_user_id) then
   raise exception 'Player not found' using errcode='P0002';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object(
   'title',b.title_fa,'description',b.description_fa,'icon_key',b.icon_key,
   'rarity',b.rarity,'unlocked_at',ub.unlocked_at
 ) order by case b.rarity when 'legendary' then 1 when 'epic' then 2 when 'rare' then 3 else 4 end,
 b.sort_order,b.title_fa),'[]'::jsonb)
 into v_badges
 from private.user_badges ub join private.badge_definitions b on b.id=ub.badge_id
 where ub.user_id=p_user_id and b.is_active;
 return jsonb_build_object('badges',v_badges,'unlocked_count',jsonb_array_length(v_badges));
end;
$function$;
revoke all on function public.get_public_player_badges(uuid) from public,anon;
grant execute on function public.get_public_player_badges(uuid) to authenticated;
