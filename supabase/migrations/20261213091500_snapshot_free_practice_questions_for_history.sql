alter table private.free_practice_session_questions
  add column if not exists question_snapshot jsonb not null default '{}'::jsonb;

update private.free_practice_session_questions sq
set question_snapshot=jsonb_build_object(
  'prompt_fa',q.prompt_fa,'difficulty',q.difficulty,'explanation_fa',q.explanation_fa,
  'source_title',q.source_title,'source_url',q.source_url,
  'source_excerpt',coalesce((select qs.supporting_excerpt from public.question_sources qs
    where qs.question_id=q.id and qs.supports_answer=true order by qs.checked_at desc limit 1),''),
  'options',(select coalesce(jsonb_agg(jsonb_build_object(
    'id',o.id,'text_fa',o.text_fa,'is_correct',o.is_correct,'option_key',o.option_key
  ) order by o.option_key),'[]'::jsonb) from public.question_options o where o.question_id=q.id)
)
from public.questions q
where q.id=sq.question_id and sq.question_snapshot='{}'::jsonb;

create or replace function private.start_free_practice(p_category_id uuid default null,p_question_count integer default 10)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_user uuid:=auth.uid(); v_session uuid; v_inserted integer; v_questions jsonb; v_category_name text;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if p_question_count<1 or p_question_count>20 then raise exception 'Question count must be between 1 and 20' using errcode='22023'; end if;
  if p_category_id is not null and not exists(select 1 from public.question_categories c where c.id=p_category_id and c.is_active) then
    raise exception 'Category not found or inactive' using errcode='P0002';
  end if;
  insert into private.free_practice_sessions(user_id,category_id,question_count)
    values(v_user,p_category_id,p_question_count) returning id into v_session;
  with candidates as (
    select q.id,q.content_version,row_number() over(order by random())::smallint as position
    from public.questions q
    where q.status='draft' and q.source_url like 'https://fa.wikipedia.org/%'
      and (p_category_id is null or q.category_id=p_category_id)
      and exists(select 1 from public.question_categories c where c.id=q.category_id and c.is_active)
      and (select count(*) from public.question_options o where o.question_id=q.id)=4
      and (select count(*) from public.question_options o where o.question_id=q.id and o.is_correct)=1
    order by random() limit p_question_count
  )
  insert into private.free_practice_session_questions(session_id,question_id,question_version,position,question_snapshot)
  select v_session,q.id,q.content_version,c.position,jsonb_build_object(
    'prompt_fa',q.prompt_fa,'difficulty',q.difficulty,'explanation_fa',q.explanation_fa,
    'source_title',q.source_title,'source_url',q.source_url,
    'source_excerpt',coalesce((select qs.supporting_excerpt from public.question_sources qs
      where qs.question_id=q.id and qs.supports_answer=true order by qs.checked_at desc limit 1),''),
    'options',(select coalesce(jsonb_agg(jsonb_build_object(
      'id',o.id,'text_fa',o.text_fa,'is_correct',o.is_correct,'option_key',o.option_key
    ) order by o.option_key),'[]'::jsonb) from public.question_options o where o.question_id=q.id)
  )
  from candidates c join public.questions q on q.id=c.id;
  get diagnostics v_inserted=row_count;
  if v_inserted=0 then
    delete from private.free_practice_sessions where id=v_session;
    raise exception 'No eligible practice questions found' using errcode='P0002';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'question_id',sq.question_id,'position',sq.position,'prompt_fa',sq.question_snapshot->>'prompt_fa',
    'difficulty',(sq.question_snapshot->>'difficulty')::integer,
    'options',(select coalesce(jsonb_agg(jsonb_build_object('id',opt->>'id','text_fa',opt->>'text_fa') order by random()),'[]'::jsonb)
      from jsonb_array_elements(sq.question_snapshot->'options') opt)
  ) order by sq.position),'[]'::jsonb)
  into v_questions from private.free_practice_session_questions sq where sq.session_id=v_session;
  select c.title_fa into v_category_name from public.question_categories c where c.id=p_category_id;
  return jsonb_build_object('session_id',v_session,'question_count',v_inserted,
    'category_title',coalesce(v_category_name,'همه دسته‌ها'),'questions',v_questions);
end;
$function$;

create or replace function private.get_free_practice_session_review(p_session_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_user uuid:=auth.uid(); v_review jsonb;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if not exists(select 1 from private.free_practice_sessions s where s.id=p_session_id and s.user_id=v_user and s.status='completed') then
    raise exception 'Practice session not found' using errcode='P0002';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'question',jsonb_build_object(
      'question_id',sq.question_id,'prompt_fa',sq.question_snapshot->>'prompt_fa',
      'options',(select coalesce(jsonb_agg(jsonb_build_object('id',opt->>'id','text_fa',opt->>'text_fa')
        order by (opt->>'option_key')::integer),'[]'::jsonb)
        from jsonb_array_elements(sq.question_snapshot->'options') opt)
    ),
    'selected_option_id',a.selected_option_id,
    'feedback',jsonb_build_object(
      'is_correct',a.is_correct,
      'correct_option',(select jsonb_build_object('id',opt->>'id','text_fa',opt->>'text_fa')
        from jsonb_array_elements(sq.question_snapshot->'options') opt where (opt->>'is_correct')::boolean limit 1),
      'explanation_fa',coalesce(sq.question_snapshot->>'explanation_fa',''),
      'source_title',sq.question_snapshot->>'source_title',
      'source_url',sq.question_snapshot->>'source_url',
      'source_excerpt',coalesce(sq.question_snapshot->>'source_excerpt','')
    )
  ) order by sq.position),'[]'::jsonb)
  into v_review
  from private.free_practice_session_questions sq
  join private.free_practice_answers a on a.session_id=sq.session_id and a.question_id=sq.question_id
  where sq.session_id=p_session_id;
  return v_review;
end;
$function$;

revoke all on function private.start_free_practice(uuid,integer) from public,anon,authenticated;
grant execute on function private.start_free_practice(uuid,integer) to authenticated;
revoke all on function private.get_free_practice_session_review(uuid) from public,anon,authenticated;
grant execute on function private.get_free_practice_session_review(uuid) to authenticated;
