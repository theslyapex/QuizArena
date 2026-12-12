-- Preserve the existing unanswered-window tie-break penalty for both duel and battle modes.
create or replace function private.get_match_state(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_me uuid := auth.uid();
  v_match public.matches%rowtype;
  v_now timestamptz;
  v_position integer;
  v_question jsonb := null;
  v_results jsonb := null;
  v_winner uuid := null;
  v_top_count integer := 0;
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
  select * into v_match from public.matches
    where id=p_match_id and mode in ('duel','battle')
    for update;
  if not found then raise exception 'Match not found' using errcode='P0002'; end if;
  v_now:=clock_timestamp();
  if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me) then
    raise exception 'You are not a participant in this match' using errcode='42501';
  end if;

  if v_match.status='countdown' and v_match.starts_at<=v_now then
    update public.matches set status='in_progress' where id=p_match_id;
    v_match.status:='in_progress';
  end if;

  if v_match.status='in_progress' and v_match.ends_at<=v_now then
    update public.match_players mp
    set response_time_ms=mp.response_time_ms+(
      select count(*)::bigint*v_match.per_question_seconds*1000
      from public.match_questions mq
      where mq.match_id=p_match_id
        and not exists(
          select 1 from public.match_answers a
          where a.match_id=p_match_id
            and a.user_id=mp.user_id
            and a.question_id=mq.question_id
        )
    )
    where mp.match_id=p_match_id;

    select count(*) into v_top_count
    from public.match_players mp
    where mp.match_id=p_match_id
      and mp.score=(select max(score) from public.match_players where match_id=p_match_id)
      and mp.correct_answers=(
        select max(correct_answers) from public.match_players
        where match_id=p_match_id
          and score=(select max(score) from public.match_players where match_id=p_match_id)
      )
      and mp.response_time_ms=(
        select min(response_time_ms) from public.match_players
        where match_id=p_match_id
          and score=(select max(score) from public.match_players where match_id=p_match_id)
          and correct_answers=(
            select max(correct_answers) from public.match_players
            where match_id=p_match_id
              and score=(select max(score) from public.match_players where match_id=p_match_id)
          )
      );
    if v_top_count=1 then
      select user_id into v_winner from public.match_players
      where match_id=p_match_id
      order by score desc,correct_answers desc,response_time_ms asc,seat asc
      limit 1;
    end if;

    with ranked as (
      select user_id,
        rank() over(order by score desc,correct_answers desc,response_time_ms asc)::smallint as placement
      from public.match_players where match_id=p_match_id
    )
    update public.match_players mp
    set placement=ranked.placement
    from ranked
    where mp.match_id=p_match_id and mp.user_id=ranked.user_id;

    update public.matches
    set status='completed',winner_user_id=v_winner,ends_at=v_now,
        result_payload=jsonb_build_object(
          'completed_at',v_now,
          'winner_user_id',v_winner,
          'ranking',(
            select jsonb_agg(jsonb_build_object(
              'user_id',mp.user_id,'display_name',p.display_name,'username',p.username,
              'placement',mp.placement,'score',mp.score,
              'correct_answers',mp.correct_answers,'response_time_ms',mp.response_time_ms
            ) order by mp.placement,mp.seat)
            from public.match_players mp
            left join public.profiles p on p.user_id=mp.user_id
            where mp.match_id=p_match_id
          )
        )
    where id=p_match_id;
    v_match.status:='completed';
    v_match.winner_user_id:=v_winner;
    v_match.ends_at:=v_now;
  end if;

  if v_match.status='in_progress' then
    v_position:=least(v_match.question_count,
      greatest(1,floor(extract(epoch from (v_now-v_match.starts_at))/v_match.per_question_seconds)::integer+1));
    select jsonb_build_object(
      'id',q.id,'position',mq."position",'prompt_fa',q.prompt_fa,'difficulty',q.difficulty,
      'options',(
        select jsonb_agg(jsonb_build_object('id',o.id,'option_key',o.option_key,'text_fa',o.text_fa) order by o.option_key)
        from public.question_options o where o.question_id=q.id
      ),
      'has_answered',exists(
        select 1 from public.match_answers a
        where a.match_id=p_match_id and a.user_id=v_me and a.question_id=q.id
      ),
      'seconds_remaining',greatest(0,ceil(
        v_match.per_question_seconds-
        extract(epoch from (v_now-(v_match.starts_at+(mq."position"-1)*v_match.per_question_seconds*interval '1 second')))
      )::integer)
    ) into v_question
    from public.match_questions mq join public.questions q on q.id=mq.question_id
    where mq.match_id=p_match_id and mq."position"=v_position;
  end if;

  if v_match.status='completed' then
    select jsonb_agg(jsonb_build_object(
      'position',mq."position",'prompt_fa',q.prompt_fa,'explanation_fa',q.explanation_fa,
      'correct_option',(
        select jsonb_build_object('id',o.id,'text_fa',o.text_fa)
        from public.question_options o where o.question_id=q.id and o.is_correct=true limit 1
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
    ) order by mq."position") into v_results
    from public.match_questions mq join public.questions q on q.id=mq.question_id
    where mq.match_id=p_match_id;
  end if;

  return jsonb_build_object(
    'match_id',v_match.id,'mode',v_match.mode,'status',v_match.status,
    'room_code',v_match.room_code,'max_players',v_match.max_players,
    'question_count',v_match.question_count,
    'per_question_seconds',v_match.per_question_seconds,
    'starts_at',v_match.starts_at,'ends_at',v_match.ends_at,
    'server_now',v_now,'winner_user_id',v_match.winner_user_id,
    'current_question',v_question,'question_results',v_results,
    'players',(
      select jsonb_agg(jsonb_build_object(
        'user_id',mp.user_id,'seat',mp.seat,'score',mp.score,
        'correct_answers',mp.correct_answers,'response_time_ms',mp.response_time_ms,
        'placement',mp.placement,'is_ready',mp.is_ready,
        'display_name',p.display_name,'username',p.username
      ) order by mp.seat)
      from public.match_players mp
      left join public.profiles p on p.user_id=mp.user_id
      where mp.match_id=p_match_id
    )
  );
end;
$function$;
