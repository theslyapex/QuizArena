create or replace function private.get_free_practice_history(p_limit integer default 20,p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_user uuid:=auth.uid(); v_history jsonb;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if p_limit<1 or p_limit>50 or p_offset<0 then raise exception 'Invalid pagination values' using errcode='22023'; end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'session_id',s.id,'category_title',coalesce(c.title_fa,'همه دسته‌ها'),'status',s.status,
    'question_count',s.question_count,'answered_questions',s.answered_questions,
    'correct_answers',s.correct_answers,'earned_coins',s.earned_coins,
    'started_at',s.started_at,'completed_at',s.completed_at
  ) order by s.started_at desc),'[]'::jsonb)
  into v_history
  from (select * from private.free_practice_sessions
    where user_id=v_user and status='completed'
    order by started_at desc limit p_limit offset p_offset) s
  left join public.question_categories c on c.id=s.category_id;
  return v_history;
end;
$function$;

create or replace function private.get_free_practice_session_review(p_session_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_user uuid:=auth.uid(); v_review jsonb;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if not exists(select 1 from private.free_practice_sessions s
    where s.id=p_session_id and s.user_id=v_user and s.status='completed') then
    raise exception 'Practice session not found' using errcode='P0002';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'question',jsonb_build_object('question_id',q.id,'prompt_fa',q.prompt_fa,
      'options',(select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'text_fa',o.text_fa)
        order by o.option_key),'[]'::jsonb) from public.question_options o where o.question_id=q.id)),
    'selected_option_id',a.selected_option_id,
    'feedback',jsonb_build_object('is_correct',a.is_correct,
      'correct_option',(select jsonb_build_object('id',o.id,'text_fa',o.text_fa)
        from public.question_options o where o.question_id=q.id and o.is_correct limit 1),
      'explanation_fa',coalesce(q.explanation_fa,''),'source_title',q.source_title,'source_url',q.source_url,
      'source_excerpt',coalesce((select qs.supporting_excerpt from public.question_sources qs
        where qs.question_id=q.id and qs.supports_answer=true order by qs.checked_at desc limit 1),''))
  ) order by sq.position),'[]'::jsonb)
  into v_review
  from private.free_practice_session_questions sq
  join public.questions q on q.id=sq.question_id
  join private.free_practice_answers a on a.session_id=sq.session_id and a.question_id=sq.question_id
  where sq.session_id=p_session_id;
  return v_review;
end;
$function$;

revoke all on function private.get_free_practice_history(integer,integer) from public,anon,authenticated;
revoke all on function private.get_free_practice_session_review(uuid) from public,anon,authenticated;
grant execute on function private.get_free_practice_history(integer,integer) to authenticated;
grant execute on function private.get_free_practice_session_review(uuid) to authenticated;

create or replace function public.get_free_practice_history(p_limit integer default 20,p_offset integer default 0)
returns jsonb language sql security invoker set search_path=''
as $function$ select private.get_free_practice_history(p_limit,p_offset); $function$;
create or replace function public.get_free_practice_session_review(p_session_id uuid)
returns jsonb language sql security invoker set search_path=''
as $function$ select private.get_free_practice_session_review(p_session_id); $function$;
revoke all on function public.get_free_practice_history(integer,integer) from public,anon;
revoke all on function public.get_free_practice_session_review(uuid) from public,anon;
grant execute on function public.get_free_practice_history(integer,integer) to authenticated;
grant execute on function public.get_free_practice_session_review(uuid) to authenticated;
