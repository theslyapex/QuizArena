-- Prepare a verified Cafe Bazaar purchase before consuming it.
-- The Edge Function calls this only after validating the signed receipt and
-- the official Bazaar Pishkhan validation response. Wallet credit remains in
-- fulfill_cafebazaar_purchase and is called only after Bazaar confirms consume.

create or replace function public.prepare_cafebazaar_purchase(
  p_user_id uuid,
  p_sku text,
  p_purchase_token text,
  p_package_name text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_product public.store_products%rowtype;
  v_purchase public.purchases%rowtype;
  v_discount bigint;
  v_subtotal bigint;
  v_tax bigint;
  v_total bigint;
begin
  if p_user_id is null
     or nullif(pg_catalog.btrim(p_sku), '') is null
     or nullif(pg_catalog.btrim(p_purchase_token), '') is null
     or p_package_name is distinct from 'ir.alishams.quiz_arena' then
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

  v_discount := pg_catalog.round(v_product.price_amount * v_product.discount_percent / 100)::bigint;
  v_subtotal := v_product.price_amount - v_discount;
  v_tax := pg_catalog.round(v_subtotal * v_product.tax_percent / 100)::bigint;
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

  if v_purchase.status in ('rejected', 'refunded') then
    raise exception 'Purchase is not eligible for fulfillment';
  end if;

  return pg_catalog.jsonb_build_object(
    'status', v_purchase.status,
    'already_processed', v_purchase.status = 'verified',
    'purchase_id', v_purchase.id
  );
end;
$$;

revoke all on function public.prepare_cafebazaar_purchase(uuid, text, text, text)
  from public, anon, authenticated;
grant execute on function public.prepare_cafebazaar_purchase(uuid, text, text, text)
  to service_role;
