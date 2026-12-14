-- Secure, idempotent fulfillment for Cafe Bazaar consumable purchases.
create or replace function public.fulfill_cafebazaar_purchase(
  p_user_id uuid,
  p_sku text,
  p_purchase_token text,
  p_order_id text,
  p_package_name text,
  p_purchase_time bigint
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_product public.store_products%rowtype;
  v_purchase public.purchases%rowtype;
  v_discount bigint;
  v_subtotal bigint;
  v_tax bigint;
  v_total bigint;
  v_tx_id uuid;
begin
  if p_user_id is null
     or nullif(btrim(p_sku), '') is null
     or nullif(btrim(p_purchase_token), '') is null
     or p_package_name <> 'ir.alishams.quiz_arena' then
    raise exception 'Invalid purchase context';
  end if;

  select *
    into v_product
    from public.store_products
   where sku = p_sku
     and is_active = true
   for share;

  if not found then
    raise exception 'Store product is unavailable';
  end if;

  v_discount := round(v_product.price_amount * v_product.discount_percent / 100)::bigint;
  v_subtotal := v_product.price_amount - v_discount;
  v_tax := round(v_subtotal * v_product.tax_percent / 100)::bigint;
  v_total := v_subtotal + v_tax;

  insert into public.purchases (
    user_id, product_id, provider, provider_purchase_id,
    status, amount_paid, currency
  )
  values (
    p_user_id, v_product.id, 'cafebazaar', p_purchase_token,
    'pending', v_total, 'IRR'
  )
  on conflict (provider, provider_purchase_id) do nothing;

  select *
    into v_purchase
    from public.purchases
   where provider = 'cafebazaar'
     and provider_purchase_id = p_purchase_token
   for update;

  if not found
     or v_purchase.user_id <> p_user_id
     or v_purchase.product_id <> v_product.id then
    raise exception 'Purchase token is already associated with another account or product';
  end if;

  if v_purchase.status = 'verified' then
    return jsonb_build_object(
      'status', 'verified',
      'already_processed', true,
      'coins', v_product.reward_coins,
      'gems', v_product.reward_gems
    );
  end if;

  if v_purchase.status in ('rejected', 'refunded') then
    raise exception 'Purchase is not eligible for fulfillment';
  end if;

  update public.purchases
     set status = 'verified',
         amount_paid = v_total,
         currency = 'IRR',
         verified_at = now()
   where id = v_purchase.id;

  insert into public.wallets (user_id, coins, gems)
  values (p_user_id, 0, 0)
  on conflict (user_id) do nothing;

  if v_product.reward_coins > 0 then
    v_tx_id := null;
    insert into public.wallet_transactions (
      user_id, currency, amount, reason, reference_type,
      reference_id, idempotency_key, metadata
    )
    values (
      p_user_id, 'coins', v_product.reward_coins, 'purchase', 'purchase',
      v_purchase.id, 'cafebazaar:' || p_purchase_token || ':coins',
      jsonb_build_object('provider', 'cafebazaar', 'sku', p_sku, 'order_id', p_order_id)
    )
    on conflict (idempotency_key) do nothing
    returning id into v_tx_id;

    if v_tx_id is not null then
      update public.wallets
         set coins = coins + v_product.reward_coins,
             updated_at = now()
       where user_id = p_user_id;
    end if;
  end if;

  if v_product.reward_gems > 0 then
    v_tx_id := null;
    insert into public.wallet_transactions (
      user_id, currency, amount, reason, reference_type,
      reference_id, idempotency_key, metadata
    )
    values (
      p_user_id, 'gems', v_product.reward_gems, 'purchase', 'purchase',
      v_purchase.id, 'cafebazaar:' || p_purchase_token || ':gems',
      jsonb_build_object('provider', 'cafebazaar', 'sku', p_sku, 'order_id', p_order_id)
    )
    on conflict (idempotency_key) do nothing
    returning id into v_tx_id;

    if v_tx_id is not null then
      update public.wallets
         set gems = gems + v_product.reward_gems,
             updated_at = now()
       where user_id = p_user_id;
    end if;
  end if;

  return jsonb_build_object(
    'status', 'verified',
    'already_processed', false,
    'coins', v_product.reward_coins,
    'gems', v_product.reward_gems,
    'amount_paid', v_total,
    'currency', 'IRR'
  );
end;
$$;

revoke all on function public.fulfill_cafebazaar_purchase(uuid, text, text, text, text, bigint)
  from public, anon, authenticated;
grant execute on function public.fulfill_cafebazaar_purchase(uuid, text, text, text, text, bigint)
  to service_role;
