create or replace function private.get_free_practice_analytics()
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_user uuid:=auth.uid(); v_daily jsonb; v_categories jsonb; v_totals jsonb; v_best jsonb;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  with days as (
    select generate_series((now() at time zone 'Asia/Tehran')::date-13,
      (now() at time zone 'Asia/Tehran')::date,interval '1 day')::date day
  ), daily_stats as (
    select (s.completed_at at time zone 'Asia/Tehran')::date day,count(*)::integer sessions,
      coalesce(sum(s.answered_questions),0)::integer answered,
      coalesce(sum(s.correct_answers),0)::integer correct,
      coalesce(sum(s.earned_coins),0)::bigint coins
    from private.free_practice_sessions s
    where s.user_id=v_user and s.status='completed'
      and s.completed_at>=(((now() at time zone 'Asia/Tehran')::date-13)::timestamp at time zone 'Asia/Tehran')
    group by 1
  )
  select coalesce(jsonb_agg(jsonb_build_object('day',to_char(d.day,'YYYY-MM-DD'),
    'sessions',coalesce(x.sessions,0),'answered',coalesce(x.answered,0),
    'correct',coalesce(x.correct,0),'coins',coalesce(x.coins,0)) order by d.day),'[]'::jsonb)
  into v_daily from days d left join daily_stats x on x.day=d.day;

  select coalesce(jsonb_agg(jsonb_build_object('category_id',c.id,
    'category_title',coalesce(c.title_fa,'بدون دسته‌بندی'),'sessions',x.sessions,
    'answered',x.answered,'correct',x.correct,
    'accuracy',case when x.answered=0 then 0 else round(x.correct::numeric*100/x.answered)::integer end)
    order by x.answered desc,c.title_fa),'[]'::jsonb)
  into v_categories
  from (select s.category_id,count(*)::integer sessions,
    coalesce(sum(s.answered_questions),0)::integer answered,
    coalesce(sum(s.correct_answers),0)::integer correct
    from private.free_practice_sessions s where s.user_id=v_user and s.status='completed'
    group by s.category_id) x
  left join public.question_categories c on c.id=x.category_id;

  select jsonb_build_object('sessions',count(*),'answered',coalesce(sum(s.answered_questions),0),
    'correct',coalesce(sum(s.correct_answers),0),'coins',coalesce(sum(s.earned_coins),0),
    'accuracy',case when coalesce(sum(s.answered_questions),0)=0 then 0
      else round(sum(s.correct_answers)::numeric*100/sum(s.answered_questions))::integer end)
  into v_totals from private.free_practice_sessions s
  where s.user_id=v_user and s.status='completed';

  select jsonb_build_object('accuracy',round(s.correct_answers::numeric*100/nullif(s.answered_questions,0))::integer,
    'correct',s.correct_answers,'answered',s.answered_questions,'completed_at',s.completed_at)
  into v_best from private.free_practice_sessions s
  where s.user_id=v_user and s.status='completed' and s.answered_questions>0
  order by (s.correct_answers::numeric/s.answered_questions) desc,s.correct_answers desc,s.completed_at desc limit 1;

  return jsonb_build_object('daily',v_daily,'categories',v_categories,
    'totals',v_totals,'best_session',coalesce(v_best,'{}'::jsonb));
end;
$function$;
revoke all on function private.get_free_practice_analytics() from public,anon,authenticated;
grant execute on function private.get_free_practice_analytics() to authenticated;
create or replace function public.get_free_practice_analytics()
returns jsonb language sql security invoker set search_path=''
as $function$ select private.get_free_practice_analytics(); $function$;
revoke all on function public.get_free_practice_analytics() from public,anon;
grant execute on function public.get_free_practice_analytics() to authenticated;
