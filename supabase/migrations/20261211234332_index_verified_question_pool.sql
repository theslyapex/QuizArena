create unique index if not exists question_sources_unique_evidence
on public.question_sources(question_id,knowledge_source_id,source_url);
create index if not exists questions_published_category_difficulty_idx
on public.questions(category_id,difficulty)
where status='published';