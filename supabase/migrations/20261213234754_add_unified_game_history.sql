create or replace function private.get_my_game_history(p_limit integer default 50, p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path = ''
as $function$
declare v_user uuid := auth.uid(); v_history jsonb;
begin
  if v_user is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  if p_limit < 1 or p_limit > 50 or p_offset < 0 then raise exception 'Invalid pagination values' using errcode = '22023'; end if;
  with entries as (
    select m.created_at as occurred_at,
      jsonb_build_object(
        'id',m.id,'type',case when m.mode='duel' then 'duel' else 'battle' end,
        'mode',m.mode,'status',m.status,'created_at',m.created_at,'finished_at',m.ends_at,
        'question_count',m.question_count,'is_ranked',m.is_ranked,'winner_user_id',m.winner_user_id,
        'my_score',mine.score,'my_correct_answers',mine.correct_answers,'my_placement',mine.placement,
        'players',coalesce((select jsonb_agg(jsonb_build_object(
          'user_id',mp.user_id,'display_name',coalesce(p.display_name,p.username,'بازیکن'),
          'avatar_path',p.avatar_path,'score',mp.score,'correct_answers',mp.correct_answers,'placement',mp.placement
        ) order by mp.placement nulls last,mp.score desc)
        from public.match_players mp join public.profiles p on p.user_id=mp.user_id where mp.match_id=m.id),'[]'::jsonb),
        'clan_a_name',ca.name,'clan_b_name',cb.name,'clan_a_tag',ca.tag,'clan_b_tag',cb.tag,
        'clan_a_score',ctm.clan_a_score,'clan_b_score',ctm.clan_b_score,'winner_clan_id',ctm.winner_clan_id
      ) as item
    from public.matches m
    join public.match_players mine on mine.match_id=m.id and mine.user_id=v_user
    left join private.clan_team_matches ctm on ctm.match_id=m.id
    left join private.clans ca on ca.id=ctm.clan_a_id
    left join private.clans cb on cb.id=ctm.clan_b_id
    where m.status='completed'
    union all
    select coalesce(mine.completed_at,c.completed_at,c.created_at) as occurred_at,
      jsonb_build_object(
        'id',c.id,'type','async','status',c.status,'created_at',c.created_at,
        'finished_at',coalesce(mine.completed_at,c.completed_at),'question_count',c.question_count,
        'opponent_user_id',opponent.user_id,'opponent_name',coalesce(opponent.display_name,opponent.username,'بازیکن'),
        'opponent_avatar_path',opponent.avatar_path,'my_score',mine.score,'my_correct_answers',mine.correct_answers,
        'opponent_score',other_attempt.score,'opponent_correct_answers',other_attempt.correct_answers,
        'winner_user_id',case when other_attempt.completed_at is null then v_user
          when mine.score>other_attempt.score then v_user when mine.score<other_attempt.score then opponent.user_id
          when mine.total_time_ms<=other_attempt.total_time_ms then v_user else opponent.user_id end,
        'is_winner',case when other_attempt.completed_at is null then null
          when mine.score>other_attempt.score then true when mine.score<other_attempt.score then false
          else mine.total_time_ms<=other_attempt.total_time_ms end
      ) as item
    from public.async_challenges c
    join public.async_challenge_attempts mine on mine.challenge_id=c.id and mine.user_id=v_user
    join public.profiles opponent on opponent.user_id=case when c.challenger_user_id=v_user then c.challenged_user_id else c.challenger_user_id end
    left join public.async_challenge_attempts other_attempt on other_attempt.challenge_id=c.id and other_attempt.user_id=opponent.user_id
    where mine.completed_at is not null
    union all
    select coalesce(mine.completed_at,c.created_at) as occurred_at,
      jsonb_build_object(
        'id',c.id,'type','clan_async','status',c.status,'created_at',c.created_at,'finished_at',mine.completed_at,
        'question_count',c.question_count,'clan_id',c.clan_id,'clan_name',cl.name,'clan_tag',cl.tag,
        'my_score',mine.score,'my_correct_answers',mine.correct_answers,
        'participants',coalesce((select jsonb_agg(jsonb_build_object(
          'user_id',p.user_id,'display_name',coalesce(pr.display_name,pr.username,'بازیکن'),
          'avatar_path',pr.avatar_path,'score',p.score,'correct_answers',p.correct_answers,
          'status',p.status,'total_time_ms',p.total_time_ms
        ) order by p.score desc,p.total_time_ms asc)
        from public.clan_async_challenge_participants p join public.profiles pr on pr.user_id=p.user_id
        where p.challenge_id=c.id),'[]'::jsonb),
        'winner_user_id',(select p.user_id from public.clan_async_challenge_participants p
          where p.challenge_id=c.id and p.status='completed' order by p.score desc,p.total_time_ms asc limit 1)
      ) as item
    from public.clan_async_challenges c
    join public.clan_async_challenge_participants mine on mine.challenge_id=c.id and mine.user_id=v_user
    join private.clans cl on cl.id=c.clan_id
    where mine.status='completed'
    union all
    select s.started_at as occurred_at,
      jsonb_build_object('id',s.id,'type','practice','status',s.status,'created_at',s.started_at,
        'finished_at',s.completed_at,'question_count',s.question_count,'answered_questions',s.answered_questions,
        'correct_answers',s.correct_answers,'earned_coins',s.earned_coins,
        'category_title',coalesce(cat.title_fa,'همه دسته‌ها')) as item
    from private.free_practice_sessions s
    left join public.question_categories cat on cat.id=s.category_id
    where s.user_id=v_user and s.status='completed'
  )
  select coalesce(jsonb_agg(item order by occurred_at desc),'[]'::jsonb) into v_history
  from (select item,occurred_at from entries order by occurred_at desc limit p_limit offset p_offset) page;
  return v_history;
end;
$function$;
revoke all on function private.get_my_game_history(integer,integer) from public,anon,authenticated;
grant execute on function private.get_my_game_history(integer,integer) to authenticated;
create or replace function public.get_my_game_history(p_limit integer default 50,p_offset integer default 0)
returns jsonb language sql security invoker set search_path=''
as $function$ select private.get_my_game_history(p_limit,p_offset); $function$;
revoke all on function public.get_my_game_history(integer,integer) from public,anon;
grant execute on function public.get_my_game_history(integer,integer) to authenticated;