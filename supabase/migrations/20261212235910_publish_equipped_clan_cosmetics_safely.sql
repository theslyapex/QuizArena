create or replace function private.get_public_clan_cosmetics(p_clan_ids uuid[])
returns jsonb language sql security definer set search_path=''
as $$
 select coalesce(jsonb_agg(jsonb_build_object('clan_id',c.id,'banner_key',l.banner_key,'flag_key',l.flag_key,'member_frame_key',l.member_frame_key,'entrance_key',l.entrance_key) order by c.id),'[]'::jsonb)
 from private.clans c left join private.clan_cosmetic_loadout l on l.clan_id=c.id
 where c.id=any(coalesce(p_clan_ids,'{}'::uuid[]))
$$;
create or replace function public.get_public_clan_cosmetics(p_clan_ids uuid[])
returns jsonb language sql security definer set search_path='' as $$ select private.get_public_clan_cosmetics(p_clan_ids); $$;
revoke all on function private.get_public_clan_cosmetics(uuid[]) from public,anon,authenticated;
revoke all on function public.get_public_clan_cosmetics(uuid[]) from public,anon;
grant execute on function public.get_public_clan_cosmetics(uuid[]) to authenticated;