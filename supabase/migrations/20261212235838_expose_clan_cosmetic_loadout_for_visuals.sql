create or replace function private.get_clan_store()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_clan uuid; v_balance bigint; v_items jsonb; v_loadout jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select cm.clan_id into v_clan from private.clan_members cm where cm.user_id=v_user and cm.left_at is null limit 1;
 if v_clan is null then return jsonb_build_object('clan_id',null,'balance',0,'items','[]'::jsonb,'loadout','{}'::jsonb); end if;
 select treasury_points into v_balance from private.clans where id=v_clan;
 select jsonb_build_object('banner_key',banner_key,'flag_key',flag_key,'member_frame_key',member_frame_key,'entrance_key',entrance_key)
 into v_loadout from private.clan_cosmetic_loadout where clan_id=v_clan;
 select coalesce(jsonb_agg(jsonb_build_object('item_key',i.item_key,'title',i.title,'description',i.description,'slot',i.slot,'rarity',i.rarity,'price_points',i.price_points,'visual_key',i.visual_key,'owned',exists(select 1 from private.clan_cosmetic_inventory x where x.clan_id=v_clan and x.item_key=i.item_key),'equipped',case i.slot when 'banner' then l.banner_key=i.item_key when 'flag' then l.flag_key=i.item_key when 'member_frame' then l.member_frame_key=i.item_key when 'entrance' then l.entrance_key=i.item_key else false end) order by i.sort_order),'[]'::jsonb)
 into v_items from private.clan_store_items i left join private.clan_cosmetic_loadout l on l.clan_id=v_clan where i.is_active;
 return jsonb_build_object('clan_id',v_clan,'balance',coalesce(v_balance,0),'items',v_items,'loadout',coalesce(v_loadout,'{}'::jsonb));
end $$;