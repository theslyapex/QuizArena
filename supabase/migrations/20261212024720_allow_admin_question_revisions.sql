-- Allow administrators to revise published questions by creating immutable new versions.
-- Historical matches continue referencing the old question_id and its unchanged content.

create table if not exists private.question_revision_history (
  id uuid primary key default gen_random_uuid(),
  root_question_id uuid not null references public.questions(id) on delete restrict,
  previous_question_id uuid not null references public.questions(id) on delete restrict,
  new_question_id uuid not null references public.questions(id) on delete restrict,
  revision_number integer not null check (revision_number > 1),
  edited_by uuid not null references auth.users(id) on delete restrict,
  before_snapshot jsonb not null,
  after_snapshot jsonb not null,
  created_at timestamptz not null default now(),
  unique(previous_question_id, revision_number)
);
revoke all on table private.question_revision_history from public, anon, authenticated;

alter table public.questions
  add column if not exists revision_of_question_id uuid references public.questions(id) on delete restrict;

create or replace function private.question_revision_snapshot(p_question_id uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'id', q.id, 'prompt_fa', q.prompt_fa, 'explanation_fa', q.explanation_fa,
    'category_id', q.category_id, 'difficulty', q.difficulty, 'status', q.status,
    'content_version', q.content_version,
    'options', coalesce((select jsonb_agg(jsonb_build_object(
      'option_key',o.option_key,'text_fa',o.text_fa,'is_correct',o.is_correct
    ) order by o.option_key) from public.question_options o where o.question_id=q.id),'[]'::jsonb),
    'sources', coalesce((select jsonb_agg(jsonb_build_object(
      'knowledge_source_id',s.knowledge_source_id,'source_url',s.source_url,
      'supporting_excerpt',s.supporting_excerpt,'supports_answer',s.supports_answer,'checked_at',s.checked_at
    ) order by s.created_at) from public.question_sources s where s.question_id=q.id),'[]'::jsonb)
  ) from public.questions q where q.id=p_question_id;
$$;

create or replace function private.revise_published_question(p_question jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_old public.questions%rowtype;
  v_new_id uuid;
  v_root_id uuid;
  v_option jsonb;
  v_source jsonb;
  v_option_count integer := 0;
  v_correct_count integer := 0;
  v_primary_source_count integer := 0;
  v_before jsonb;
  v_after jsonb;
begin
  if not private.is_question_admin() then
    raise exception 'Question administrator access required' using errcode='42501';
  end if;
  if nullif(p_question->>'id','') is null then
    raise exception 'Published question id is required' using errcode='22023';
  end if;

  select * into v_old from public.questions
  where id=(p_question->>'id')::uuid for update;
  if not found or v_old.status <> 'published' or v_old.published_at is null then
    raise exception 'Only currently published questions can be revised' using errcode='55000';
  end if;

  if jsonb_typeof(p_question->'options') <> 'array'
     or jsonb_array_length(p_question->'options') <> 4 then
    raise exception 'Exactly four options are required' using errcode='23514';
  end if;
  if jsonb_typeof(p_question->'sources') <> 'array'
     or jsonb_array_length(p_question->'sources') < 1 then
    raise exception 'At least one evidence source is required' using errcode='23514';
  end if;
  select count(*) filter(where coalesce((x->>'is_correct')::boolean,false))
    into v_correct_count from jsonb_array_elements(p_question->'options') x;
  if v_correct_count <> 1 then
    raise exception 'Exactly one option must be correct' using errcode='23514';
  end if;
  if nullif(btrim(p_question->>'prompt_fa'),'') is null
     or char_length(btrim(p_question->>'explanation_fa')) < 20
     or (p_question->>'difficulty')::integer not between 1 and 5 then
    raise exception 'Question text, explanation, or difficulty is invalid' using errcode='23514';
  end if;

  select count(*) into v_primary_source_count
  from jsonb_array_elements(p_question->'sources') x
  join public.knowledge_sources ks on ks.id=(x->>'knowledge_source_id')::uuid
  where coalesce((x->>'supports_answer')::boolean,true)
    and ks.trust_level='primary' and ks.is_active=true;
  if v_primary_source_count < 1 then
    raise exception 'At least one active primary source supporting the answer is required' using errcode='23514';
  end if;

  v_before := private.question_revision_snapshot(v_old.id);
  v_root_id := coalesce(v_old.revision_of_question_id,v_old.id);

  insert into public.questions(
    category_id,prompt_fa,explanation_fa,difficulty,status,content_version,
    revision_of_question_id,reviewed_at,reviewed_by,review_notes,published_at
  ) values (
    (p_question->>'category_id')::uuid,btrim(p_question->>'prompt_fa'),
    btrim(p_question->>'explanation_fa'),(p_question->>'difficulty')::smallint,
    'draft',v_old.content_version+1,v_root_id,now(),auth.uid()::text,
    'نسخه اصلاح‌شده سؤال ' || v_old.id::text,null
  ) returning id into v_new_id;

  for v_option in select value from jsonb_array_elements(p_question->'options') loop
    v_option_count := v_option_count+1;
    if nullif(btrim(v_option->>'text_fa'),'') is null then
      raise exception 'Option text cannot be empty' using errcode='23514';
    end if;
    insert into public.question_options(question_id,option_key,text_fa,is_correct)
    values(v_new_id,v_option_count,btrim(v_option->>'text_fa'),coalesce((v_option->>'is_correct')::boolean,false));
  end loop;

  for v_source in select value from jsonb_array_elements(p_question->'sources') loop
    insert into public.question_sources(
      question_id,knowledge_source_id,source_url,supporting_excerpt,supports_answer,checked_at
    ) values (
      v_new_id,(v_source->>'knowledge_source_id')::uuid,btrim(v_source->>'source_url'),
      btrim(v_source->>'supporting_excerpt'),coalesce((v_source->>'supports_answer')::boolean,true),now()
    );
  end loop;

  update public.questions set status='published',published_at=clock_timestamp(),updated_at=clock_timestamp()
  where id=v_new_id;
  update public.questions set status='retired',updated_at=clock_timestamp()
  where id=v_old.id and status='published';

  v_after := private.question_revision_snapshot(v_new_id);
  insert into private.question_revision_history(
    root_question_id,previous_question_id,new_question_id,revision_number,edited_by,before_snapshot,after_snapshot
  ) values (v_root_id,v_old.id,v_new_id,v_old.content_version+1,auth.uid(),v_before,v_after);
  return v_new_id;
end;
$$;

create or replace function public.revise_published_question(p_question jsonb)
returns uuid language sql security invoker set search_path = ''
as $$ select private.revise_published_question(p_question); $$;

revoke all on function private.question_revision_snapshot(uuid) from public,anon,authenticated;
revoke all on function private.revise_published_question(jsonb) from public,anon;
grant execute on function private.revise_published_question(jsonb) to authenticated;
revoke all on function public.revise_published_question(jsonb) from public,anon;
grant execute on function public.revise_published_question(jsonb) to authenticated;
