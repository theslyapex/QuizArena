alter table public.store_products
  add column if not exists discount_percent numeric(5,2) not null default 0,
  add column if not exists tax_percent numeric(5,2) not null default 10;

alter table public.store_products
  drop constraint if exists store_products_discount_percent_check,
  add constraint store_products_discount_percent_check
    check (discount_percent >= 0 and discount_percent <= 100),
  drop constraint if exists store_products_tax_percent_check,
  add constraint store_products_tax_percent_check
    check (tax_percent >= 0 and tax_percent <= 100);

alter table public.store_products
  drop constraint if exists store_products_product_type_check,
  add constraint store_products_product_type_check
    check (product_type = any (array['gem_pack','coin_pack','bundle_pack','vip','cosmetic','battle_pass']::text[]));
