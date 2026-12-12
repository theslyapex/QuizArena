-- Grant and auto-equip an exclusive profile frame to the finalized season champion.
insert into private.game_shop_items
  (item_key,title_fa,description_fa,item_type,currency,price,icon_key,effect_payload,is_active,sort_order)
values
  ('frame_season_champion','قاب اسطوره فصل','قاب اختصاصی قهرمان فصل؛ فقط با کسب رتبه نخست در پایان فصل دریافت می‌شود.','cosmetic','gems',1,'emoji_events',
   '{"slot":"profile_frame","style":"season_champion","reward_only":true}'::jsonb,false,0)
on conflict (item_key) do update set title_fa=excluded.title_fa,description_fa=excluded.description_fa,
  item_type=excluded.item_type,effect_payload=excluded.effect_payload,is_active=false,price=1;

create or replace function private.equip_game_cosmetic(p_item_key text)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_user uuid:=auth.uid(); v_item private.game_shop_items%rowtype; v_slot text;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_item from private.game_shop_items where item_key=p_item_key and item_type='cosmetic'
   and (is_active or effect_payload->>'reward_only'='true');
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
 else raise exception 'Invalid cosmetic slot' using errcode='22023'; end if;
 return jsonb_build_object('success',true,'slot',v_slot,'item_key',p_item_key);
end;
$function$;

create or replace function private.award_season_champion_frame()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare v_winner uuid;
begin
 if new.status<>'finished' or old.status='finished' then return new; end if;
 select se.user_id into v_winner from public.season_entries se
 where se.season_id=new.id and se.matches_played>0
 order by se.points desc,se.wins desc,se.podiums desc,se.total_score desc,se.updated_at asc limit 1;
 if v_winner is null then return new; end if;
 insert into public.inventory(user_id,item_key,quantity) values(v_winner,'frame_season_champion',1)
 on conflict(user_id,item_key) do update set quantity=greatest(public.inventory.quantity,1);
 insert into private.player_cosmetic_equipment(user_id,profile_frame_key,updated_at)
 values(v_winner,'frame_season_champion',now())
 on conflict(user_id) do update set profile_frame_key='frame_season_champion',updated_at=now();
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 values(v_winner,'season_champion','قهرمان فصل شدی!',
   'قاب اختصاصی اسطوره فصل به مجموعه ظاهرهایت اضافه شد.',
   jsonb_build_object('season_id',new.id,'season_number',new.season_number,'cosmetic_key','frame_season_champion'));
 return new;
end;
$function$;
drop trigger if exists award_season_champion_frame on public.seasons;
create trigger award_season_champion_frame after update of status on public.seasons
for each row execute function private.award_season_champion_frame();
