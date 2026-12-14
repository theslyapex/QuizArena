insert into public.store_products
  (sku, title_fa, description_fa, product_type, price_amount, price_currency, reward_coins, reward_gems, discount_percent, tax_percent, is_active)
values
  ('qa_test_coin_1', 'بسته آزمایشی سکه', 'محصول رایگان برای آزمایش کامل پرداخت کافه‌بازار و تحویل سکه.', 'coin_pack', 0, 'IRR', 100, 0, 0, 0, true)
on conflict (sku) do update set
  title_fa = excluded.title_fa,
  description_fa = excluded.description_fa,
  product_type = excluded.product_type,
  price_amount = excluded.price_amount,
  price_currency = excluded.price_currency,
  reward_coins = excluded.reward_coins,
  reward_gems = excluded.reward_gems,
  discount_percent = excluded.discount_percent,
  tax_percent = excluded.tax_percent,
  is_active = excluded.is_active;
