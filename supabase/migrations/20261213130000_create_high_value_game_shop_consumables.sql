create table if not exists private.game_shop_items (
 item_key text primary key,
 title_fa text not null,
 description_fa text not null,
 item_type text not null check(item_type in ('consumable','cosmetic')),
 currency text not null check(currency in ('coins','gems')),
 price bigint not null check(price>0),
 icon_key text not null,
 effect_payload jsonb not null default '{}'::jsonb,
 is_active boolean not null default true,
 sort_order integer not null default 100,
 created_at timestamptz not null default now()
);
alter table private.game_shop_items enable row level security;
revoke all on private.game_shop_items from public,anon,authenticated;

insert into private.game_shop_items(item_key,title_fa,description_fa,item_type,currency,price,icon_key,effect_payload,sort_order)
values
 ('remove_two_options','حذف دو گزینه اشتباه','در تمرین آزاد، دو گزینه نادرست از سؤال حذف می‌شوند.','consumable','coins',100,'filter_2',jsonb_build_object('effect','remove_two_options','allowed_modes',jsonb_build_array('free_practice')),10),
 ('question_hint','راهنمایی سؤال','یک راهنمایی کوتاه برای رسیدن به پاسخ درست دریافت کن.','consumable','coins',75,'lightbulb',jsonb_build_object('effect','question_hint','allowed_modes',jsonb_build_array('free_practice')),20),
 ('skip_question','عبور از سؤال','در تمرین آزاد از سؤال فعلی عبور کن و به سؤال بعدی برو.','consumable','coins',200,'skip_next',jsonb_build_object('effect','skip_question','allowed_modes',jsonb_build_array('free_practice')),30),
 ('show_explanation','توضیح تکمیلی','توضیح پاسخ را در تمرین آزاد مشاهده کن.','consumable','coins',60,'menu_book',jsonb_build_object('effect','show_explanation','allowed_modes',jsonb_build_array('free_practice')),40)
on conflict(item_key) do update set
 title_fa=excluded.title_fa,description_fa=excluded.description_fa,item_type=excluded.item_type,
 currency=excluded.currency,price=excluded.price,icon_key=excluded.icon_key,
 effect_payload=excluded.effect_payload,is_active=true,sort_order=excluded.sort_order;

create or replace function private.get_game_shop_catalog()
returns jsonb language sql stable security definer set search_path=''
as $$
 select jsonb_build_object('items',coalesce(jsonb_agg(jsonb_build_object(
  'item_key',i.item_key,'title_fa',i.title_fa,'description_fa',i.description_fa,
  'item_type',i.item_type,'currency',i.currency,'price',i.price,'icon_key',i.icon_key,
  'owned_quantity',coalesce(inv.quantity,0)
 ) order by i.sort_order,i.price),'[]'::jsonb))
 from private.game_shop_items i
 left join public.inventory inv on inv.item_key=i.item_key and inv.user_id=auth.uid()
 where i.is_active
$$;

create or replace function private.purchase_game_shop_item(p_item_key text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_user uuid:=auth.uid();
 v_item private.game_shop_items%rowtype;
 v_balance bigint;
 v_tx text;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_item from private.game_shop_items where item_key=p_item_key and is_active for share;
 if not found then raise exception 'Shop item not found' using errcode='P0002'; end if;
 if v_item.item_type<>'consumable' then raise exception 'This item cannot be purchased yet' using errcode='22023'; end if;
 if v_item.currency='coins' then
  update public.wallets set coins=coins-v_item.price,updated_at=clock_timestamp()
  where user_id=v_user and coins>=v_item.price returning coins into v_balance;
 else
  update public.wallets set gems=gems-v_item.price,updated_at=clock_timestamp()
  where user_id=v_user and gems>=v_item.price returning gems into v_balance;
 end if;
 if not found then raise exception 'Insufficient balance' using errcode='22003'; end if;
 insert into public.inventory(user_id,item_key,quantity)
 values(v_user,v_item.item_key,1)
 on conflict(user_id,item_key) do update set quantity=public.inventory.quantity+1;
 v_tx:='shop-item:'||v_user::text||':'||gen_random_uuid()::text;
 insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,idempotency_key,metadata)
 values(v_user,v_item.currency,-v_item.price,'purchase','shop_item',v_tx,
  jsonb_build_object('item_key',v_item.item_key,'title_fa',v_item.title_fa,'unit_price',v_item.price));
 return jsonb_build_object('success',true,'item_key',v_item.item_key,'quantity_added',1,
  'price',v_item.price,'currency',v_item.currency,'remaining_balance',v_balance);
end;
$$;

create or replace function public.get_game_shop_catalog()
returns jsonb language sql security definer set search_path=''
as $$ select private.get_game_shop_catalog(); $$;
create or replace function public.purchase_game_shop_item(p_item_key text)
returns jsonb language sql security definer set search_path=''
as $$ select private.purchase_game_shop_item(p_item_key); $$;

revoke all on function private.get_game_shop_catalog() from public,anon,authenticated;
revoke all on function private.purchase_game_shop_item(text) from public,anon,authenticated;
revoke all on function public.get_game_shop_catalog() from public,anon;
revoke all on function public.purchase_game_shop_item(text) from public,anon;
grant execute on function public.get_game_shop_catalog() to authenticated;
grant execute on function public.purchase_game_shop_item(text) to authenticated;
