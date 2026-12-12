create table if not exists private.player_cosmetic_equipment (
  user_id uuid primary key references auth.users(id) on delete cascade,
  profile_frame_key text references private.game_shop_items(item_key) on delete set null,
  chat_effect_key text references private.game_shop_items(item_key) on delete set null,
  entrance_effect_key text references private.game_shop_items(item_key) on delete set null,
  updated_at timestamptz not null default now()
);
alter table private.player_cosmetic_equipment enable row level security;
revoke all on private.player_cosmetic_equipment from public, anon, authenticated;

insert into private.game_shop_items
(item_key,title_fa,description_fa,item_type,currency,price,icon_key,effect_payload,is_active,sort_order)
values
('frame_obsidian_sovereign','قاب فرمانروای آبسیدین','قابی تیره با فلزکاری مشکی، رگه‌های طلایی و هاله سلطنتی.','cosmetic','gems',3000,'shield','{"slot":"profile_frame","style":"obsidian_sovereign","rarity":"epic"}',true,201),
('frame_celestial_crown','تاج کیهانی','قاب چندلایه با سنگ‌های آبی درخشان و تاج نورانی.','cosmetic','gems',5000,'crown','{"slot":"profile_frame","style":"celestial_crown","rarity":"epic"}',true,202),
('frame_royal_nebula','سحابی سلطنتی','ترکیب بنفش عمیق، ذرات ستاره‌ای و حلقه‌های طلایی متحرک‌نما.','cosmetic','gems',8000,'auto_awesome','{"slot":"profile_frame","style":"royal_nebula","rarity":"legendary"}',true,203),
('frame_aurora_emperor','امپراتور شفق','قاب کریستالی با طیف شفق قطبی و جزئیات طلایی.','cosmetic','gems',12000,'diamond','{"slot":"profile_frame","style":"aurora_emperor","rarity":"legendary"}',true,204),
('frame_eternal_champion','قهرمان جاودان','نشان قاب فوق‌نادر با حلقه‌های چندگانه و هاله طلایی سلطنتی.','cosmetic','gems',18000,'workspace_premium','{"slot":"profile_frame","style":"eternal_champion","rarity":"mythic"}',true,205),
('chat_golden_ink','جوهر زرین','حاشیه طلایی و درخشش ظریف برای حباب پیام‌های شما.','cosmetic','gems',2500,'edit','{"slot":"chat_effect","style":"golden_ink","rarity":"epic"}',true,301),
('chat_plasma_pulse','تپش پلاسما','حباب پیام با هاله بنفش و خطوط انرژی آبی.','cosmetic','gems',4500,'bolt','{"slot":"chat_effect","style":"plasma_pulse","rarity":"epic"}',true,302),
('chat_nebula_trail','رد سحابی','پس‌زمینه کهکشانی و مرزهای چندرنگ برای پیام‌ها.','cosmetic','gems',7000,'flare','{"slot":"chat_effect","style":"nebula_trail","rarity":"legendary"}',true,303),
('chat_royal_aura','هاله پادشاهی','افکت اختصاصی پیام با قاب طلایی و درخشش بنفش سلطنتی.','cosmetic','gems',11000,'stars','{"slot":"chat_effect","style":"royal_aura","rarity":"legendary"}',true,304),
('entry_thunder_arrival','ورود صاعقه‌ای','نمایش ورود با هاله الکتریکی و نشان برق‌آسا.','cosmetic','gems',4000,'flash_on','{"slot":"entrance_effect","style":"thunder_arrival","rarity":"epic"}',true,401),
('entry_rift_portal','دروازه بُعد','افکت ورود با حلقه پورتال و شکاف فضایی.','cosmetic','gems',7500,'blur_circular','{"slot":"entrance_effect","style":"rift_portal","rarity":"legendary"}',true,402),
('entry_celestial_descent','فرود آسمانی','ورود با پرتوهای نور، ستاره‌ها و هاله کیهانی.','cosmetic','gems',12000,'flare','{"slot":"entrance_effect","style":"celestial_descent","rarity":"legendary"}',true,403),
('entry_sovereign_cinematic','ورود امپراتور','افکت سینمایی ویژه با قاب سلطنتی و انفجار ذرات طلایی.','cosmetic','gems',20000,'military_tech','{"slot":"entrance_effect","style":"sovereign_cinematic","rarity":"mythic"}',true,404)
on conflict(item_key) do update set title_fa=excluded.title_fa,description_fa=excluded.description_fa,item_type=excluded.item_type,currency=excluded.currency,price=excluded.price,icon_key=excluded.icon_key,effect_payload=excluded.effect_payload,is_active=true,sort_order=excluded.sort_order;

create or replace function private.get_game_shop_catalog()
returns jsonb language sql stable security definer set search_path=''
as $$
 select jsonb_build_object('items',coalesce(jsonb_agg(jsonb_build_object(
  'item_key',i.item_key,'title_fa',i.title_fa,'description_fa',i.description_fa,
  'item_type',i.item_type,'currency',i.currency,'price',i.price,'icon_key',i.icon_key,
  'effect_payload',i.effect_payload,'owned_quantity',coalesce(inv.quantity,0)
 ) order by i.sort_order,i.price),'[]'::jsonb))
 from private.game_shop_items i
 left join public.inventory inv on inv.item_key=i.item_key and inv.user_id=auth.uid()
 where i.is_active
$$;

create or replace function private.purchase_game_shop_item(p_item_key text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_item private.game_shop_items%rowtype; v_balance bigint; v_tx text; v_owned integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_item from private.game_shop_items where item_key=p_item_key and is_active for share;
 if not found then raise exception 'Shop item not found' using errcode='P0002'; end if;
 select coalesce(quantity,0) into v_owned from public.inventory where user_id=v_user and item_key=p_item_key;
 if v_item.item_type='cosmetic' and coalesce(v_owned,0)>0 then raise exception 'Cosmetic already owned' using errcode='23505'; end if;
 if v_item.currency='coins' then
  update public.wallets set coins=coins-v_item.price,updated_at=clock_timestamp() where user_id=v_user and coins>=v_item.price returning coins into v_balance;
 else
  update public.wallets set gems=gems-v_item.price,updated_at=clock_timestamp() where user_id=v_user and gems>=v_item.price returning gems into v_balance;
 end if;
 if not found then raise exception 'Insufficient balance' using errcode='22003'; end if;
 insert into public.inventory(user_id,item_key,quantity) values(v_user,v_item.item_key,1)
 on conflict(user_id,item_key) do update set quantity=public.inventory.quantity+1;
 v_tx:='shop-item:'||v_user::text||':'||gen_random_uuid()::text;
 insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,idempotency_key,metadata)
 values(v_user,v_item.currency,-v_item.price,'purchase','shop_item',v_tx,jsonb_build_object('item_key',v_item.item_key,'title_fa',v_item.title_fa,'unit_price',v_item.price));
 return jsonb_build_object('success',true,'item_key',v_item.item_key,'quantity_added',1,'price',v_item.price,'currency',v_item.currency,'remaining_balance',v_balance);
end;
$$;

create or replace function private.get_my_cosmetic_loadout()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_row private.player_cosmetic_equipment%rowtype;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 insert into private.player_cosmetic_equipment(user_id) values(v_user) on conflict do nothing;
 select * into v_row from private.player_cosmetic_equipment where user_id=v_user;
 return jsonb_build_object('profile_frame_key',v_row.profile_frame_key,'chat_effect_key',v_row.chat_effect_key,'entrance_effect_key',v_row.entrance_effect_key);
end;
$$;

create or replace function private.equip_game_cosmetic(p_item_key text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_item private.game_shop_items%rowtype; v_slot text;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_item from private.game_shop_items where item_key=p_item_key and is_active and item_type='cosmetic';
 if not found then raise exception 'Cosmetic not found' using errcode='P0002'; end if;
 if not exists(select 1 from public.inventory where user_id=v_user and item_key=p_item_key and quantity>0) then raise exception 'Cosmetic not owned' using errcode='42501'; end if;
 v_slot:=v_item.effect_payload->>'slot';
 insert into private.player_cosmetic_equipment(user_id) values(v_user) on conflict do nothing;
 if v_slot='profile_frame' then update private.player_cosmetic_equipment set profile_frame_key=p_item_key,updated_at=now() where user_id=v_user;
 elsif v_slot='chat_effect' then update private.player_cosmetic_equipment set chat_effect_key=p_item_key,updated_at=now() where user_id=v_user;
 elsif v_slot='entrance_effect' then update private.player_cosmetic_equipment set entrance_effect_key=p_item_key,updated_at=now() where user_id=v_user;
 else raise exception 'Invalid cosmetic slot' using errcode='22023'; end if;
 return jsonb_build_object('success',true,'slot',v_slot,'item_key',p_item_key);
end;
$$;

create or replace function private.get_public_player_cosmetics(p_user_id uuid)
returns jsonb language sql stable security definer set search_path=''
as $$
 select jsonb_build_object('profile_frame_key',e.profile_frame_key,'chat_effect_key',e.chat_effect_key,'entrance_effect_key',e.entrance_effect_key)
 from private.player_cosmetic_equipment e
 where e.user_id=p_user_id and exists(select 1 from public.profiles p where p.user_id=p_user_id)
$$;

create or replace function public.get_my_cosmetic_loadout()
returns jsonb language sql security definer set search_path=''
as $$ select private.get_my_cosmetic_loadout(); $$;
create or replace function public.equip_game_cosmetic(p_item_key text)
returns jsonb language sql security definer set search_path=''
as $$ select private.equip_game_cosmetic(p_item_key); $$;
create or replace function public.get_public_player_cosmetics(p_user_id uuid)
returns jsonb language sql security definer set search_path=''
as $$ select coalesce(private.get_public_player_cosmetics(p_user_id),'{}'::jsonb); $$;

revoke all on function private.get_game_shop_catalog() from public,anon,authenticated;
revoke all on function private.purchase_game_shop_item(text) from public,anon,authenticated;
revoke all on function private.get_my_cosmetic_loadout() from public,anon,authenticated;
revoke all on function private.equip_game_cosmetic(text) from public,anon,authenticated;
revoke all on function private.get_public_player_cosmetics(uuid) from public,anon,authenticated;
revoke all on function public.get_my_cosmetic_loadout() from public,anon;
revoke all on function public.equip_game_cosmetic(text) from public,anon;
revoke all on function public.get_public_player_cosmetics(uuid) from public,anon;
grant execute on function public.get_game_shop_catalog() to authenticated;
grant execute on function public.purchase_game_shop_item(text) to authenticated;
grant execute on function public.get_my_cosmetic_loadout() to authenticated;
grant execute on function public.equip_game_cosmetic(text) to authenticated;
grant execute on function public.get_public_player_cosmetics(uuid) to authenticated;
