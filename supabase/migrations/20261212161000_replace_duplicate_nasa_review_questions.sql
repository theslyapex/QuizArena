WITH r AS (SELECT * FROM jsonb_to_recordset($data$[{"old":"منظومه شمسی چند سیاره کوتوله رسمیِ نام‌گذاری‌شده دارد؟","prompt":"ایستگاه فضایی بین‌المللی حداکثر چند فضاپیما را می‌تواند هم‌زمان به خود متصل کند؟","explanation":"ناسا می‌گوید ایستگاه فضایی بین‌المللی می‌تواند هم‌زمان میزبان اتصال هشت فضاپیما باشد.","excerpt":"Eight spaceships can be connected to the space station at once.","answer":"هشت فضاپیما","options":["شش فضاپیما","هفت فضاپیما","هشت فضاپیما","ده فضاپیما"]},{"old":"ایستگاه فضایی بین‌المللی از چه ماه و سالی به‌طور پیوسته سکونت داشته است؟","prompt":"طبق اطلاعات ناسا، چند نوع فضاپیمای باری مختلف برای رساندن محموله و تدارکات به ایستگاه فضایی بین‌المللی به کار می‌روند؟","explanation":"ناسا چهار نوع فضاپیمای باری را نام می‌برد: سایگنوس، دراگون، اچ‌تی‌وی ژاپن و پروگرس روسیه.","excerpt":"Four different cargo spacecraft deliver science, cargo and supplies: Northrop Grumman’s Cygnus, SpaceX’s Dragon, JAXA’s HTV, and the Russian Progress.","answer":"چهار نوع","options":["دو نوع","سه نوع","چهار نوع","شش نوع"]},{"old":"ایستگاه فضایی بین‌المللی تقریباً هر چند دقیقه یک بار زمین را دور می‌زند؟","prompt":"سامانه بازیابی آب ایستگاه فضایی بین‌المللی وابستگی خدمه به آب ارسالی با فضاپیماهای باری را تقریباً چند درصد کاهش می‌دهد؟","explanation":"طبق اطلاعات ناسا، سامانه بازیابی آب وابستگی خدمه به آب ارسالی را حدود ۶۵ درصد کاهش می‌دهد.","excerpt":"The Water Recovery System reduces crew dependence on water delivered by a cargo spacecraft by 65 percent","answer":"۶۵ درصد","options":["۲۵ درصد","۴۰ درصد","۶۵ درصد","۸۰ درصد"]},{"old":"ایستگاه فضایی بین‌المللی در یک شبانه‌روز تقریباً چند بار به دور زمین می‌چرخد؟","prompt":"ایستگاه فضایی بین‌المللی برای تولید برق خود چند آرایه خورشیدی اصلی دارد؟","explanation":"ناسا هشت آرایه خورشیدی را برای تولید توان الکتریکی ایستگاه فضایی بین‌المللی ذکر می‌کند.","excerpt":"Power Generation: 8 solar arrays provide 75 to 90 kilowatts of power","answer":"هشت آرایه","options":["چهار آرایه","شش آرایه","هشت آرایه","دوازده آرایه"]}]$data$::jsonb) AS x(old text,prompt text,explanation text,excerpt text,answer text,options jsonb)),
changed AS (
 UPDATE public.questions q SET prompt_fa=r.prompt,explanation_fa=r.explanation,updated_at=now()
 FROM r WHERE q.prompt_fa=r.old AND q.status='review' RETURNING q.id,q.prompt_fa
), opts AS (
 UPDATE public.question_options o SET text_fa=x.value #>> '{}',is_correct=(x.value #>> '{}'=r.answer)
 FROM changed c JOIN r ON r.prompt=c.prompt_fa
 CROSS JOIN LATERAL jsonb_array_elements(r.options) WITH ORDINALITY x(value,ord)
 WHERE o.question_id=c.id AND o.option_key=x.ord
 RETURNING o.question_id
), src AS (
 UPDATE public.question_sources s SET supporting_excerpt=r.excerpt
 FROM changed c JOIN r ON r.prompt=c.prompt_fa
 WHERE s.question_id=c.id RETURNING s.question_id
)
SELECT (SELECT count(*) FROM changed) questions_revised,(SELECT count(*) FROM opts) options_updated,(SELECT count(*) FROM src) sources_updated;