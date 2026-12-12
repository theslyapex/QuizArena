-- Expand the quiz taxonomy for a balanced 1,000-question bank.

insert into public.question_categories(slug,title_fa,description_fa,sort_order,is_active) values
('geography','جغرافیا','کشورها، پایتخت‌ها، عوارض طبیعی، نقشه‌ها و جغرافیای انسانی',9,true),
('economics','اقتصاد','مفاهیم اقتصادی، تاریخ اقتصاد، تجارت و اقتصاد ایران و جهان',10,true),
('politics-civics','سیاست و حکومت','نظام‌های سیاسی، نهادهای حکومتی، روابط بین‌الملل و دیپلماسی',11,true),
('arts-literature','هنر و ادبیات','ادبیات ایران و جهان، نویسندگان، آثار هنری و تاریخ هنر',12,true),
('sports','ورزش','تاریخ ورزش، رقابت‌ها، قوانین و دستاوردهای ورزشی',13,true)
on conflict(slug) do update set title_fa=excluded.title_fa,description_fa=excluded.description_fa,sort_order=excluded.sort_order,is_active=true;
