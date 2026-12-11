insert into public.question_sources(question_id,knowledge_source_id,source_url,supporting_excerpt,supports_answer)
select q.id,ks.id,v.url,v.excerpt,true
from (values
 ('منظومه شمسی چند سیاره دارد؟','https://science.nasa.gov/dwarf-planets/pluto/','Pluto was once our solar system''s ninth planet, but has been reclassified as a dwarf planet.'),
 ('ماه تقریباً در چند روز زمینی یک بار به دور زمین می‌گردد؟','https://science.nasa.gov/moon/facts/#h-orbit-and-rotation','The Moon completes an orbit in 27 Earth days; from our perspective, it appears to orbit us every 29 days.'),
 ('طول یک روز در مریخ تقریباً چند ساعت است؟','https://science.nasa.gov/mars/facts/#h-orbit-and-rotation','Martian days are called sols, short for solar day.'),
 ('یک سال در سیاره مریخ تقریباً چند روز زمینی طول می‌کشد؟','https://science.nasa.gov/mars/facts/#h-orbit-and-rotation','Mars takes longer to orbit the Sun because it is farther away.'),
 ('یک سال در سیاره مشتری تقریباً معادل چند سال زمینی است؟','https://science.nasa.gov/jupiter/jupiter-facts/#h-orbit-and-rotation','Jupiter completes an orbit in about 12 Earth years (4,333 Earth days).')
) as v(prompt_fa,url,excerpt)
join public.questions q on q.prompt_fa=v.prompt_fa and q.status='published'
join public.knowledge_sources ks on ks.domain='science.nasa.gov'
where not exists(select 1 from public.question_sources old where old.question_id=q.id and old.source_url=v.url);

