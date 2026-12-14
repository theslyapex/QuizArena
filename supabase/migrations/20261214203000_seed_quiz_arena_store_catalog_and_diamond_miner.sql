insert into public.store_products
  (sku, title_fa, description_fa, product_type, price_amount, price_currency, reward_coins, reward_gems, discount_percent, tax_percent, is_active)
values
  ('qa_coin_5000', 'بسته ۵ هزار سکه', '۵٬۰۰۰ سکه برای خرید ابزارها و امکانات بازی.', 'coin_pack', 490000, 'IRR', 5000, 0, 0, 10, true),
  ('qa_coin_15000', 'بسته ۱۵ هزار سکه', '۱۵٬۰۰۰ سکه برای پیشرفت سریع‌تر در بازی.', 'coin_pack', 990000, 'IRR', 15000, 0, 0, 10, true),
  ('qa_coin_40000', 'بسته ۴۰ هزار سکه', '۴۰٬۰۰۰ سکه برای استفاده از امکانات رقابتی.', 'coin_pack', 1990000, 'IRR', 40000, 0, 0, 10, true),
  ('qa_coin_100000', 'بسته ۱۰۰ هزار سکه', '۱۰۰٬۰۰۰ سکه برای بازیکنان فعال.', 'coin_pack', 3990000, 'IRR', 100000, 0, 0, 10, true),
  ('qa_coin_250000', 'بسته ۲۵۰ هزار سکه', '۲۵۰٬۰۰۰ سکه برای خریدهای بزرگ‌تر در بازی.', 'coin_pack', 7990000, 'IRR', 250000, 0, 0, 10, true),
  ('qa_coin_600000', 'بسته ۶۰۰ هزار سکه', '۶۰۰٬۰۰۰ سکه، بسته‌ای ویژه برای رقابت جدی.', 'coin_pack', 14990000, 'IRR', 600000, 0, 0, 10, true),
  ('qa_gem_50', 'بسته ۵۰ الماس', '۵۰ الماس ویژه برای خرید آیتم‌های ممتاز.', 'gem_pack', 1490000, 'IRR', 0, 50, 0, 10, true),
  ('qa_gem_150', 'بسته ۱۵۰ الماس', '۱۵۰ الماس برای دسترسی به امکانات ویژه.', 'gem_pack', 3990000, 'IRR', 0, 150, 0, 10, true),
  ('qa_gem_350', 'بسته ۳۵۰ الماس', '۳۵۰ الماس برای خرید آیتم‌های ارزشمند.', 'gem_pack', 8990000, 'IRR', 0, 350, 0, 10, true),
  ('qa_gem_800', 'بسته ۸۰۰ الماس', '۸۰۰ الماس برای بازیکنان حرفه‌ای.', 'gem_pack', 17990000, 'IRR', 0, 800, 0, 10, true),
  ('qa_gem_2000', 'بسته ۲ هزار الماس', '۲٬۰۰۰ الماس، انتخابی ممتاز برای بازیکنان جدی.', 'gem_pack', 39990000, 'IRR', 0, 2000, 0, 10, true),
  ('qa_gem_5000', 'بسته ۵ هزار الماس', '۵٬۰۰۰ الماس برای خریدهای بزرگ و امکانات انحصاری.', 'gem_pack', 89990000, 'IRR', 0, 5000, 0, 10, true),
  ('qa_bundle_warrior', 'بسته جنگجو', '۱۵٬۰۰۰ سکه و ۵۰ الماس با ۱۰٪ تخفیف بسته‌ای.', 'bundle_pack', 2480000, 'IRR', 15000, 50, 10, 10, true),
  ('qa_bundle_ruler', 'بسته فرمانروا', '۱۰۰٬۰۰۰ سکه و ۳۵۰ الماس با ۱۵٪ تخفیف بسته‌ای.', 'bundle_pack', 12980000, 'IRR', 100000, 350, 15, 10, true),
  ('qa_bundle_emperor', 'بسته امپراتور', '۲۵۰٬۰۰۰ سکه و ۸۰۰ الماس با ۲۰٪ تخفیف بسته‌ای.', 'bundle_pack', 25980000, 'IRR', 250000, 800, 20, 10, true),
  ('qa_gem_miner_300000', 'معدنچی الماس', '۳۰۰٬۰۰۰ الماس ویژه برای بازیکنان ممتاز. قیمت پایه پیش از مالیات.', 'gem_pack', 50000000, 'IRR', 0, 300000, 0, 10, true)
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
