create or replace function private.get_question_admin_page(
  p_status text default null,
  p_limit integer default 50,
  p_offset integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_result jsonb;
  v_limit integer := greatest(1, least(coalesce(p_limit,50),100));
  v_offset integer := greatest(0, coalesce(p_offset,0));
  v_status text := nullif(p_status,'all');
begin
  if not private.is_question_admin() then
    raise exception 'Question administrator access required' using errcode='42501';
  end if;
  if v_status is not null and v_status not in ('draft','review','published','retired') then
    raise exception 'Invalid question status' using errcode='22023';
  end if;
  select jsonb_build_object(
    'categories', coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'title_fa',c.title_fa,'slug',c.slug) order by c.sort_order,c.title_fa) from public.question_categories c where c.is_active),'[]'::jsonb),
    'sources', coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'publisher',s.publisher,'domain',s.domain,'trust_level',s.trust_level,'is_active',s.is_active) order by s.publisher) from public.knowledge_sources s where s.is_active),'[]'::jsonb),
    'counts', jsonb_build_object(
      'all',(select count(*) from public.questions),
      'draft',(select count(*) from public.questions where status='draft'),
      'review',(select count(*) from public.questions where status='review'),
      'published',(select count(*) from public.questions where status='published'),
      'retired',(select count(*) from public.questions where status='retired')),
    'total_count',(select count(*) from public.questions q where v_status is null or q.status=v_status),
    'limit',v_limit,'offset',v_offset,
    'questions',coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',q.id,'prompt_fa',q.prompt_fa,'explanation_fa',q.explanation_fa,
        'category_id',q.category_id,'category_title',c.title_fa,'difficulty',q.difficulty,
        'status',q.status,'content_version',q.content_version,'created_at',q.created_at,
        'review_notes',q.review_notes,'reviewed_at',q.reviewed_at,'reviewed_by',q.reviewed_by,
        'options',coalesce((select jsonb_agg(jsonb_build_object('id',o.id,'option_key',o.option_key,'text_fa',o.text_fa,'is_correct',o.is_correct) order by o.option_key) from public.question_options o where o.question_id=q.id),'[]'::jsonb),
        'sources',coalesce((select jsonb_agg(jsonb_build_object('id',qs.id,'knowledge_source_id',qs.knowledge_source_id,'publisher',ks.publisher,'source_url',qs.source_url,'supporting_excerpt',qs.supporting_excerpt,'supports_answer',qs.supports_answer,'checked_at',qs.checked_at) order by ks.publisher) from public.question_sources qs join public.knowledge_sources ks on ks.id=qs.knowledge_source_id where qs.question_id=q.id),'[]'::jsonb)
      ) order by q.created_at desc)
      from (select * from public.questions where v_status is null or status=v_status order by created_at desc limit v_limit offset v_offset) q
      join public.question_categories c on c.id=q.category_id
    ),'[]'::jsonb)
  ) into v_result;
  return v_result;
end;
$function$;

create or replace function public.get_question_admin_page(p_status text default null,p_limit integer default 50,p_offset integer default 0)
returns jsonb language sql security definer set search_path = ''
as $function$ select private.get_question_admin_page(p_status,p_limit,p_offset); $function$;
revoke all on function public.get_question_admin_page(text,integer,integer) from public,anon;
grant execute on function public.get_question_admin_page(text,integer,integer) to authenticated;
