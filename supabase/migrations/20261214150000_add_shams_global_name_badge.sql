alter table private.player_cosmetic_equipment
  add column if not exists shams_badge_key text references private.game_shop_items(item_key) on delete set null;

insert into private.game_shop_items
(item_key,title_fa,description_fa,item_type,currency,price,icon_key,effect_payload,is_active,sort_order)
values
('badge_shams','شمس','نشان ویژه شمس، گوی نورانی نئونی با تپش زنده و هاله‌های درخشان که کنار نام بازیکن در سراسر بازی نمایش داده می‌شود.','cosmetic','gems',300000,'flare',
 '{"slot":"name_badge","style":"shams","rarity":"mythic","global":true}',true,1)
on conflict(item_key) do update set title_fa=excluded.title_fa,description_fa=excluded.description_fa,
 item_type=excluded.item_type,currency=excluded.currency,price=excluded.price,icon_key=excluded.icon_key,
 effect_payload=excluded.effect_payload,is_active=true,sort_order=excluded.sort_order;

create or replace function private.get_my_cosmetic_loadout()
returns jsonb language sql stable security definer set search_path=''
as $$
 select jsonb_build_object(
  'profile_frame_key',e.profile_frame_key,'chat_effect_key',e.chat_effect_key,
  'entrance_effect_key',e.entrance_effect_key,'shams_badge_key',e.shams_badge_key
 )
 from (select auth.uid() as user_id) u
 left join private.player_cosmetic_equipment e on e.user_id=u.user_id
 where u.user_id is not null
$$;

create or replace function private.equip_game_cosmetic(p_item_key text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_item private.game_shop_items%rowtype; v_slot text;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_item from private.game_shop_items
 where item_key=p_item_key and is_active and item_type='cosmetic';
 if not found then raise exception 'Cosmetic not found' using errcode='P0002'; end if;
 if not exists(select 1 from public.inventory where user_id=v_user and item_key=p_item_key and quantity>0) then
  raise exception 'Cosmetic not owned' using errcode='42501';
 end if;
 v_slot:=v_item.effect_payload->>'slot';
 insert into private.player_cosmetic_equipment(user_id) values(v_user) on conflict do nothing;
 if v_slot='profile_frame' then
  update private.player_cosmetic_equipment set profile_frame_key=p_item_key,updated_at=now() where user_id=v_user;
 elsif v_slot='chat_effect' then
  update private.player_cosmetic_equipment set chat_effect_key=p_item_key,updated_at=now() where user_id=v_user;
 elsif v_slot='entrance_effect' then
  update private.player_cosmetic_equipment set entrance_effect_key=p_item_key,updated_at=now() where user_id=v_user;
 elsif v_slot='name_badge' and p_item_key='badge_shams' then
  update private.player_cosmetic_equipment set shams_badge_key=p_item_key,updated_at=now() where user_id=v_user;
 else
  raise exception 'Invalid cosmetic slot' using errcode='22023';
 end if;
 return jsonb_build_object('success',true,'slot',v_slot,'item_key',p_item_key);
end;
$$;

create or replace function private.get_public_player_cosmetics(p_user_id uuid)
returns jsonb language sql stable security definer set search_path=''
as $$
 select jsonb_build_object(
  'profile_frame_key',e.profile_frame_key,'chat_effect_key',e.chat_effect_key,
  'entrance_effect_key',e.entrance_effect_key,'shams_badge_key',e.shams_badge_key
 )
 from private.player_cosmetic_equipment e
 where e.user_id=p_user_id
 and exists(select 1 from public.profiles p where p.user_id=p_user_id)
$$;