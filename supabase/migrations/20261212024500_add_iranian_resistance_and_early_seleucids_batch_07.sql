-- Quiz Arena question bank, batch 07.
-- 12 sourced draft questions. Keep unpublished until editorial review.
-- Source evidence is stored per question in public.question_sources.

WITH batch AS (
  SELECT *
  FROM (VALUES
  ('پس از کشته‌شدن داریوش سوم در سال ۳۳۰ پیش از میلاد، کدام ساتراپ هخامنشی خود را شاه اعلام کرد؟','بسوس، ساتراپ باختر، پس از مرگ داریوش سوم با نام اردشیر خود را شاه خواند.','3','بسوس، ساتراپ باختر','https://www.iranicaonline.org/articles/alexander-the-great/','As soon as Bessos proclaimed himself king, under the name Artaxerxes','[{"k":1,"t":"مَزایوس","c":false},{"k":2,"t":"بسوس","c":true},{"k":3,"t":"آریوبرزن","c":false},{"k":4,"t":"فراتافرنه","c":false}]'::jsonb),
  ('بسوس در زمان داریوش سوم ساتراپی کدام منطقه را در اختیار داشت؟','دانشنامه ایرانیکا بسوس را ساتراپ باختر معرفی می‌کند.','2','Bessos, the satrap of Bactria','https://www.iranicaonline.org/articles/alexander-the-great/','At first this was led by Bessos, the satrap of Bactria.','[{"k":1,"t":"مصر","c":false},{"k":2,"t":"باختر","c":true},{"k":3,"t":"بابل","c":false},{"k":4,"t":"لیدی","c":false}]'::jsonb),
  ('پس از دستگیری بسوس، کدام رهبر مقاومت را در باختر و سغد ادامه داد؟','پس از دستگیری بسوس، اسپیتامن رهبری مبارزه در باختر و سغد را ادامه داد.','2','Spitamenes and the revolt','https://www.iranicaonline.org/articles/alexander-the-great/','the struggle in Bactria and Sogdiana was kept up by Spitamenes','[{"k":1,"t":"اسپیتامن","c":true},{"k":2,"t":"مَزایوس","c":false},{"k":3,"t":"اُکسیارتس","c":false},{"k":4,"t":"آریوبرزن","c":false}]'::jsonb),
  ('کدام دو ناحیه کانون اصلی مقاومت سازمان‌یافته پس از مرگ داریوش سوم شدند؟','ایرانیکا مقاومت پس از مرگ داریوش را به‌ویژه در باختر و سغد برجسته می‌کند.','2','Resistance in Bactria and Sogdiana','https://www.iranicaonline.org/articles/alexander-the-great/','the struggle in Bactria and Sogdiana was kept up by Spitamenes','[{"k":1,"t":"مصر و فنیقیه","c":false},{"k":2,"t":"باختر و سغد","c":true},{"k":3,"t":"لیدیه و ایونیه","c":false},{"k":4,"t":"بابل و عیلام","c":false}]'::jsonb),
  ('طبق گزارش دانشنامه ایرانیکا، بسوس و اسپیتامن در مقطعی از مقاومت خود با کدام گروه‌های کوچ‌رو متحد بودند؟','ایرانیکا از اتحادهای دیرینه هر دو رهبر با سران سکاها در آن سوی رود سیردریا یاد می‌کند.','3','Alliances with the Sacae','https://www.iranicaonline.org/articles/alexander-the-great/','both Bessos and Spitamenes could, for the time at least, count on long-standing alliances with the chiefs of the Sacae beyond the Syr Darya','[{"k":1,"t":"سران سکاها","c":true},{"k":2,"t":"فراعنه مصر","c":false},{"k":3,"t":"شهرهای یونانی ایونیه","c":false},{"k":4,"t":"دولت‌شهرهای فنیقی","c":false}]'::jsonb),
  ('پس از مرگ داریوش سوم در هیرکانی، مقاومت سنگین در باختر و سغد تقریباً چند سال ادامه یافت؟','مدخل ایرانیکا می‌گوید پس از مرگ داریوش، حدود سه سال نبرد سنگین ادامه یافت.','3','Three years of heavy fighting','https://www.iranicaonline.org/articles/alexander-the-great/','Darius’s death in Hyrcania was followed by three years of heavy fighting','[{"k":1,"t":"یک سال","c":false},{"k":2,"t":"دو سال","c":false},{"k":3,"t":"سه سال","c":true},{"k":4,"t":"هفت سال","c":false}]'::jsonb),
  ('اسکندر برای تضعیف نفوذ سیاسی اشراف سغدی و باختری چه اقدامی انجام داد؟','ایرانیکا می‌گوید اسکندر مهاجران نظامی یونانی‌ـ‌مقدونی را در پادگان‌ها، دژها و شهرهای تازه مستقر کرد تا برتری اجتماعی‌ـ‌سیاسی اشراف محلی محدود شود.','3','Military colonists in Bactria and Sogdiana','https://www.iranicaonline.org/articles/alexander-the-great/','thereby putting an end to the socio-political dominance of the Sogdo-Bactrian nobility','[{"k":1,"t":"انحلال همه ساتراپی‌ها","c":false},{"k":2,"t":"استقرار مهاجران نظامی و ایجاد پادگان‌ها","c":true},{"k":3,"t":"واگذاری کامل منطقه به مصر","c":false},{"k":4,"t":"انتقال پایتخت به آتن","c":false}]'::jsonb),
  ('روکسانا، همسر باختری اسکندر، دختر کدام شخصیت محلی بود؟','مدخل تخصصی ایرانیکا درباره روکسانا تصریح می‌کند که پدر او اکسیارتس، از بزرگان باختری، بود.','2','Roxane, daughter of Oxyartes','https://www.iranicaonline.org/articles/rhoxane/rhoxane-ii-alexanders-wife/','whose father, Oxyartes (q.v.), is called a Bactrian in all the sources','[{"k":1,"t":"بسوس","c":false},{"k":2,"t":"اکسیارتس","c":true},{"k":3,"t":"اسپیتامن","c":false},{"k":4,"t":"ساتibarزانس","c":false}]'::jsonb),
  ('اسکندر در چه سالی با روکسانا، شاهزاده‌خانم باختری، ازدواج کرد؟','دانشنامه ایرانیکا ازدواج اسکندر با روکسانا را در بهار سال ۳۲۷ پیش از میلاد قرار می‌دهد.','2','Marriage to Roxane in 327 BCE','https://www.iranicaonline.org/articles/alexander-the-great/','Alexander’s marriage to the Bactrian princess Roxana in the spring of 327','[{"k":1,"t":"۳۳۱ پیش از میلاد","c":false},{"k":2,"t":"۳۳۰ پیش از میلاد","c":false},{"k":3,"t":"۳۲۷ پیش از میلاد","c":true},{"k":4,"t":"۳۲۳ پیش از میلاد","c":false}]'::jsonb),
  ('پس از مرگ اسکندر در سال ۳۲۳ پیش از میلاد، آنتیپاتر کدام ساتراپی را به سلوکوس واگذار کرد؟','مدخل سلوکوس در ایرانیکا می‌گوید آنتیپاتر ساتراپی ثروتمند و مرکزی بابل را به سلوکوس داد.','3','Seleucus receives Babylonia','https://www.iranicaonline.org/articles/seleucus-kings/','gave him the rich and centrally located satrapy of Babylonia','[{"k":1,"t":"مصر","c":false},{"k":2,"t":"بابل","c":true},{"k":3,"t":"ماد","c":false},{"k":4,"t":"سوریه","c":false}]'::jsonb),
  ('سلوکوس پس از رانده‌شدن از بابل در سال ۳۱۵ پیش از میلاد، در چه سالی دوباره آن را تصرف کرد؟','ایرانیکا بازگشت سلوکوس و بازپس‌گیری ساتراپی بابل را در سال ۳۱۲ پیش از میلاد ثبت می‌کند.','3','Seleucus recaptures Babylonia in 312 BCE','https://www.iranicaonline.org/articles/seleucus-kings/','Seleucus recaptured his satrapy in 312','[{"k":1,"t":"۳۱۵ پیش از میلاد","c":false},{"k":2,"t":"۳۱۲ پیش از میلاد","c":true},{"k":3,"t":"۳۰۵ پیش از میلاد","c":false},{"k":4,"t":"۳۰۱ پیش از میلاد","c":false}]'::jsonb),
  ('تأسیس شاهنشاهی سلوکی معمولاً به کدام بازه زمانی نسبت داده می‌شود؟','مدخل ایرانیکا درباره شاهنشاهی سلوکی، تأسیس آن به دست سلوکوس یکم نیکاتور را در سال‌های ۳۱۲/۳۱۱ پیش از میلاد قرار می‌دهد.','2','Foundation of the Seleucid Empire','https://www.iranicaonline.org/articles/seleucid-empire/','founded in 312/311 BCE','[{"k":1,"t":"۳۳۱/۳۳۰ پیش از میلاد","c":false},{"k":2,"t":"۳۲۳/۳۲۲ پیش از میلاد","c":false},{"k":3,"t":"۳۱۲/۳۱۱ پیش از میلاد","c":true},{"k":4,"t":"۳۰۱/۳۰۰ پیش از میلاد","c":false}]'::jsonb)
  ) AS v(prompt_fa,explanation_fa,difficulty,source_title,source_url,excerpt,options)
),
inserted AS (
  INSERT INTO public.questions(category_id,prompt_fa,explanation_fa,difficulty,status,source_title,source_url)
  SELECT '86cb56ed-2c26-41ef-87cd-5cc0e06ae7a9'::uuid,prompt_fa,explanation_fa,difficulty::smallint,'draft',source_title,source_url
  FROM batch RETURNING id,prompt_fa,source_url
),
options_insert AS (
  INSERT INTO public.question_options(question_id,option_key,text_fa,is_correct)
  SELECT i.id,(o->>'k')::smallint,o->>'t',(o->>'c')::boolean
  FROM inserted i JOIN batch b USING(prompt_fa)
  CROSS JOIN LATERAL jsonb_array_elements(b.options) o
  RETURNING question_id
)
INSERT INTO public.question_sources(question_id,knowledge_source_id,source_url,supporting_excerpt,supports_answer,checked_at)
SELECT i.id,'c5ecf8c0-6d71-4e88-ac31-f384618b0f46'::uuid,i.source_url,b.excerpt,true,now()
FROM inserted i JOIN batch b USING(prompt_fa);
