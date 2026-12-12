create or replace function private.get_my_cosmetic_loadout()
returns jsonb language sql stable security definer set search_path=''
as $$
 select jsonb_build_object(
  'profile_frame_key',e.profile_frame_key,
  'chat_effect_key',e.chat_effect_key,
  'entrance_effect_key',e.entrance_effect_key
 )
 from (select auth.uid() as user_id) u
 left join private.player_cosmetic_equipment e on e.user_id=u.user_id
 where u.user_id is not null
$$;