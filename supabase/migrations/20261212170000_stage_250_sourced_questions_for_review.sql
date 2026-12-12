WITH option_stats AS (
 SELECT q.id,count(o.id) AS option_count,count(*) FILTER (WHERE o.is_correct) AS correct_count,
        max(o.text_fa) FILTER (WHERE o.is_correct) AS correct_answer
 FROM public.questions q JOIN public.question_options o ON o.question_id=q.id
 WHERE q.status='draft' GROUP BY q.id
), eligible AS (
 SELECT q.id,os.correct_answer,
        EXISTS(SELECT 1 FROM public.question_sources s JOIN public.knowledge_sources k ON k.id=s.knowledge_source_id
               WHERE s.question_id=q.id AND s.supports_answer AND k.is_active AND k.trust_level='primary') AS has_primary,
        length(trim(coalesce(q.explanation_fa,'')))>=20 AS has_explanation,
        q.created_at
 FROM public.questions q JOIN option_stats os ON os.id=q.id
 WHERE q.status='draft' AND os.option_count=4 AND os.correct_count=1
   AND EXISTS(SELECT 1 FROM public.question_sources s JOIN public.knowledge_sources k ON k.id=s.knowledge_source_id
              WHERE s.question_id=q.id AND s.supports_answer AND k.is_active)
), chosen AS (
 SELECT id,correct_answer,has_primary,has_explanation
 FROM eligible ORDER BY has_primary DESC,has_explanation DESC,created_at ASC LIMIT 250
), updated AS (
 UPDATE public.questions q SET status='review',
   explanation_fa=CASE WHEN length(trim(coalesce(q.explanation_fa,'')))>=20 THEN q.explanation_fa
     ELSE 'پاسخ صحیح این پرسش «'||c.correct_answer||'» است. این رکورد از مجموعه PersianMCQ وارد مرحله بازبینی شده و پیش از انتشار باید پاسخ آن با منبع پیوست‌شده تطبیق داده شود.' END,
   review_notes=concat_ws(E'\n',nullif(q.review_notes,''),'انتقال گروهی به صف بازبینی در بسته ۲۵۰تایی؛ دارای چهار گزینه، دقیقاً یک پاسخ صحیح و پیوند منبع. انتشار فقط پس از بررسی محتوایی و تطبیق شاهد منبع مجاز است.'),
   updated_at=now()
 FROM chosen c WHERE q.id=c.id
 RETURNING q.id,c.has_primary,c.has_explanation
)
SELECT count(*) moved_to_review,count(*) FILTER(WHERE has_primary) with_primary_source,
       count(*) FILTER(WHERE has_explanation) with_existing_explanation,
       count(*) FILTER(WHERE NOT has_explanation) explanation_added
FROM updated;