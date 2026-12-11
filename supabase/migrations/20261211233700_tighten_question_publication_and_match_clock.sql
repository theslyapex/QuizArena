-- Recalculate server time after acquiring the match row lock.
drop trigger if exists questions_publication_guard on public.questions;
create trigger questions_publication_guard before insert or update on public.questions for each row execute function private.guard_question_publication();
CREATE OR REPLACE FUNCTION private.get_match_state(p_match_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid := auth.uid();
  v_match public.matches%rowtype;
  v_now timestamptz;
  v_position integer;
  v_question jsonb := null;
  v_results jsonb := null;
  v_winner uuid := null;
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
  select * into v_match from public.matches where id=p_match_id and mode='duel' for update;
  if not found then raise exception 'Match not found' using errcode='P0002'; end if;
  v_now := clock_timestamp();
  v_now := clock_timestamp();
  if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me) then
    raise exception 'You are not a participant in this match' using errcode='42501';
  end if;

  if v_match.status='countdown' and v_match.starts_at<=v_now then
    update public.matches set status='in_progress' where id=p_match_id;
    v_match.status := 'in_progress';
  end if;

  if v_match.status='in_progress' and v_match.ends_at<=v_now then
    select case when count(*) filter (
      where mp.score=(select max(score) from public.match_players where match_id=p_match_id)
        and mp.correct_answers=(select max(correct_answers) from public.match_players
          where match_id=p_match_id and score=(select max(score) from public.match_players where match_id=p_match_id))
        and mp.response_time_ms=(select min(response_time_ms) from public.match_players
          where match_id=p_match_id
            and score=(select max(score) from public.match_players where match_id=p_match_id)
            and correct_answers=(select max(correct_answers) from public.match_players
              where match_id=p_match_id and score=(select max(score) from public.match_players where match_id=p_match_id)))
    )=1
    then (array_agg(mp.user_id order by mp.score desc,mp.correct_answers desc,mp.response_time_ms asc,mp.seat asc))[1]
    else null end
    into v_winner
    from public.match_players mp where mp.match_id=p_match_id;

    update public.matches
    set status='completed',winner_user_id=v_winner,ends_at=v_now,
        result_payload=jsonb_build_object('completed_at',v_now,'winner_user_id',v_winner)
    where id=p_match_id;
    v_match.status := 'completed';
    v_match.winner_user_id := v_winner;
    v_match.ends_at := v_now;
  end if;

  if v_match.status in ('countdown','in_progress') then
    if v_match.status='in_progress' then
      v_position := least(v_match.question_count,
        greatest(1,floor(extract(epoch from (v_now-v_match.starts_at))/v_match.per_question_seconds)::integer+1));
      select jsonb_build_object(
        'id',q.id,
        'position',mq."position",
        'prompt_fa',q.prompt_fa,
        'difficulty',q.difficulty,
        'options',(
          select jsonb_agg(jsonb_build_object('id',o.id,'option_key',o.option_key,'text_fa',o.text_fa)
            order by o.option_key)
          from public.question_options o where o.question_id=q.id
        ),
        'has_answered',exists(select 1 from public.match_answers a
          where a.match_id=p_match_id and a.user_id=v_me and a.question_id=q.id),
        'seconds_remaining',greatest(0,ceil(
          v_match.per_question_seconds -
          extract(epoch from (v_now-(v_match.starts_at+(mq."position"-1)*v_match.per_question_seconds*interval '1 second')))
        )::integer)
      ) into v_question
      from public.match_questions mq
      join public.questions q on q.id=mq.question_id
      where mq.match_id=p_match_id and mq."position"=v_position;
    end if;
  end if;

  if v_match.status='completed' then
    select jsonb_agg(jsonb_build_object(
      'position',mq."position",
      'prompt_fa',q.prompt_fa,
      'explanation_fa',q.explanation_fa,
      'correct_option',(
        select jsonb_build_object('id',o.id,'text_fa',o.text_fa)
        from public.question_options o
        where o.question_id=q.id and o.is_correct=true limit 1
      ),
      'sources',(
        select jsonb_agg(jsonb_build_object(
          'publisher',ks.publisher,'title',qsrc.supporting_excerpt,
          'url',qsrc.source_url,'checked_at',qsrc.checked_at
        ))
        from public.question_sources qsrc
        join public.knowledge_sources ks on ks.id=qsrc.knowledge_source_id
        where qsrc.question_id=q.id and qsrc.supports_answer=true
      )
    ) order by mq."position")
    into v_results
    from public.match_questions mq
    join public.questions q on q.id=mq.question_id
    where mq.match_id=p_match_id;
  end if;

  return jsonb_build_object(
    'match_id',v_match.id,
    'status',v_match.status,
    'question_count',v_match.question_count,
    'per_question_seconds',v_match.per_question_seconds,
    'starts_at',v_match.starts_at,
    'ends_at',v_match.ends_at,
    'server_now',v_now,
    'winner_user_id',v_match.winner_user_id,
    'current_question',v_question,
    'players',(
      select jsonb_agg(jsonb_build_object(
        'user_id',mp.user_id,'seat',mp.seat,'score',mp.score,
        'correct_answers',mp.correct_answers,'response_time_ms',mp.response_time_ms,
        'is_ready',mp.is_ready,'display_name',p.display_name,'username',p.username
      ) order by mp.seat)
      from public.match_players mp
      left join public.profiles p on p.user_id=mp.user_id
      where mp.match_id=p_match_id
    ),
    'question_results',v_results
  );
end;
$function$;

CREATE OR REPLACE FUNCTION private.submit_match_answer(p_match_id uuid, p_question_id uuid, p_selected_option_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid := auth.uid();
  v_match public.matches%rowtype;
  v_position integer;
  v_question_start timestamptz;
  v_now timestamptz;
  v_elapsed_ms integer;
  v_is_correct boolean;
  v_points integer := 0;
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;

  select * into v_match from public.matches
  where id=p_match_id and mode='duel'
  for update;
  if not found then raise exception 'Match not found' using errcode='P0002'; end if;
  v_now := clock_timestamp();
  v_now := clock_timestamp();
  if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me) then
    raise exception 'You are not a participant in this match' using errcode='42501';
  end if;
  if v_match.status='countdown' and v_match.starts_at<=v_now then
    update public.matches set status='in_progress' where id=p_match_id;
    v_match.status := 'in_progress';
  end if;
  if v_match.status <> 'in_progress' then
    raise exception 'Match is not accepting answers' using errcode='55000';
  end if;

  v_position := floor(extract(epoch from (v_now-v_match.starts_at))/v_match.per_question_seconds)::integer+1;
  if v_position < 1 or v_position > v_match.question_count then
    raise exception 'Question time has ended' using errcode='57014';
  end if;
  if not exists(select 1 from public.match_questions where match_id=p_match_id and "position"=v_position and question_id=p_question_id) then
    raise exception 'This is not the active question' using errcode='22023';
  end if;
  if p_selected_option_id is null or not exists(
    select 1 from public.question_options
    where id=p_selected_option_id and question_id=p_question_id
  ) then
    raise exception 'Invalid answer option' using errcode='22023';
  end if;

  v_question_start := v_match.starts_at + ((v_position-1)*v_match.per_question_seconds)*interval '1 second';
  v_elapsed_ms := greatest(0,floor(extract(epoch from (v_now-v_question_start))*1000)::integer);
  if v_elapsed_ms >= v_match.per_question_seconds*1000 then
    raise exception 'Time for this question has expired' using errcode='57014';
  end if;

  select is_correct into v_is_correct
  from public.question_options
  where id=p_selected_option_id and question_id=p_question_id;

  if v_is_correct then
    v_points := 100 + floor(
      ((v_match.per_question_seconds*1000-v_elapsed_ms)::numeric
        /(v_match.per_question_seconds*1000))*50
    )::integer;
  end if;

  insert into public.match_answers(match_id,user_id,question_id,selected_option_id,is_correct,response_time_ms)
  values(p_match_id,v_me,p_question_id,p_selected_option_id,v_is_correct,v_elapsed_ms);

  update public.match_players
  set score=score+v_points,
      correct_answers=correct_answers+(case when v_is_correct then 1 else 0 end),
      response_time_ms=response_time_ms+v_elapsed_ms
  where match_id=p_match_id and user_id=v_me;

  return jsonb_build_object('accepted',true,'points_awarded',v_points,'answered_at',v_now);
exception
  when unique_violation then
    raise exception 'You have already answered this question' using errcode='23505';
end;
$function$;