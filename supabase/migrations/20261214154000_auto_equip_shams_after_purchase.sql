create or replace function private.purchase_game_shop_item(p_item_key text, p_quantity integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 v_user uuid:=auth.uid(); v_item private.game_shop_items%rowtype; v_balance bigint;
 v_tx text; v_owned integer; v_total bigint;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if p_quantity is null or p_quantity<1 or p_quantity>1000 then raise exception 'Quantity must be between 1 and 1000' using errcode='22023'; end if;
 select * into v_item from private.game_shop_items where item_key=p_item_key and is_active for share;
 if not found then raise exception 'Shop item not found' using errcode='P0002'; end if;
 if v_item.item_type<>'consumable' and p_quantity<>1 then raise exception 'Only consumables support bulk purchase' using errcode='22023'; end if;
 if v_item.item_type='cosmetic' then
  perform pg_advisory_xact_lock(hashtextextended(v_user::text||':'||p_item_key,0));
  select coalesce(quantity,0) into v_owned from public.inventory where user_id=v_user and item_key=p_item_key;
  if coalesce(v_owned,0)>0 then raise exception 'Cosmetic already owned' using errcode='23505'; end if;
 end if;
 v_total:=v_item.price::bigint*p_quantity::bigint;
 if v_item.currency='coins' then
  update public.wallets set coins=coins-v_total,updated_at=clock_timestamp() where user_id=v_user and coins>=v_total returning coins into v_balance;
 else
  update public.wallets set gems=gems-v_total,updated_at=clock_timestamp() where user_id=v_user and gems>=v_total returning gems into v_balance;
 end if;
 if not found then raise exception 'Insufficient balance' using errcode='22003'; end if;
 insert into public.inventory(user_id,item_key,quantity) values(v_user,v_item.item_key,p_quantity)
 on conflict(user_id,item_key) do update set quantity=public.inventory.quantity+excluded.quantity;
 if v_item.effect_payload->>'slot'='name_badge' and v_item.item_key='badge_shams' then
  insert into private.player_cosmetic_equipment(user_id,shams_badge_key) values(v_user,v_item.item_key)
  on conflict(user_id) do update set shams_badge_key=excluded.shams_badge_key,updated_at=now();
 end if;
 v_tx:='shop-item:'||v_user::text||':'||gen_random_uuid()::text;
 insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,idempotency_key,metadata)
 values(v_user,v_item.currency,-v_total,'purchase','shop_item',v_tx,
  jsonb_build_object('item_key',v_item.item_key,'title_fa',v_item.title_fa,'unit_price',v_item.price,'quantity',p_quantity,'total_price',v_total));
 return jsonb_build_object('success',true,'item_key',v_item.item_key,'quantity_added',p_quantity,
  'unit_price',v_item.price,'price',v_total,'currency',v_item.currency,'remaining_balance',v_balance);
end;
$$;

create or replace function private.purchase_game_shop_item(p_item_key text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_item private.game_shop_items%rowtype; v_balance bigint; v_tx text; v_owned integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_item from private.game_shop_items where item_key=p_item_key and is_active for share;
 if not found then raise exception 'Shop item not found' using errcode='P0002'; end if;
 if v_item.item_type='cosmetic' then
  perform pg_advisory_xact_lock(hashtextextended(v_user::text||':'||p_item_key,0));
  select coalesce(quantity,0) into v_owned from public.inventory where user_id=v_user and item_key=p_item_key;
  if coalesce(v_owned,0)>0 then raise exception 'Cosmetic already owned' using errcode='23505'; end if;
 end if;
 if v_item.currency='coins' then
  update public.wallets set coins=coins-v_item.price,updated_at=clock_timestamp() where user_id=v_user and coins>=v_item.price returning coins into v_balance;
 else
  update public.wallets set gems=gems-v_item.price,updated_at=clock_timestamp() where user_id=v_user and gems>=v_item.price returning gems into v_balance;
 end if;
 if not found then raise exception 'Insufficient balance' using errcode='22003'; end if;
 insert into public.inventory(user_id,item_key,quantity) values(v_user,v_item.item_key,1)
 on conflict(user_id,item_key) do update set quantity=public.inventory.quantity+1;
 if v_item.effect_payload->>'slot'='name_badge' and v_item.item_key='badge_shams' then
  insert into private.player_cosmetic_equipment(user_id,shams_badge_key) values(v_user,v_item.item_key)
  on conflict(user_id) do update set shams_badge_key=excluded.shams_badge_key,updated_at=now();
 end if;
 v_tx:='shop-item:'||v_user::text||':'||gen_random_uuid()::text;
 insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,idempotency_key,metadata)
 values(v_user,v_item.currency,-v_item.price,'purchase','shop_item',v_tx,jsonb_build_object('item_key',v_item.item_key,'title_fa',v_item.title_fa,'unit_price',v_item.price));
 return jsonb_build_object('success',true,'item_key',v_item.item_key,'quantity_added',1,'price',v_item.price,'currency',v_item.currency,'remaining_balance',v_balance);
end;
$$;