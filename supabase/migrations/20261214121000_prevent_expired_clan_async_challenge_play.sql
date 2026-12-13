create or replace function public.get_clan_async_challenge_state(p_challenge_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $function$
declare
  v_user uuid:=auth.uid(); v_c public.clan_async_challenges%rowtype;
  v_p public.clan_async_challenge_participants%rowtype;
  v_now timestamptz:=clock_timestamp(); v_qid uuid; v_prompt text; v_options jsonb;
  v_elapsed integer; v_remaining integer; v_members jsonb;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  select * into v_c from public.clan_async_challenges where id=p_challenge_id;
  if not found then raise exception 'Challenge not found' using errcode='P0002'; end if;
  if not private.is_active_clan_member(v_c.clan_id,v_user) then
    raise exception 'Only active clan members can view this challenge' using errcode='42501';
  end if;
  select * into v_p from public.clan_async_challenge_participants
    where challenge_id=p_challenge_id and user_id=v_user for update;
  if not found then raise exception 'You were not invited to this challenge' using errcode='42501'; end if;
  if v_c.status='open' and v_c.expires_at<=v_now then
    update public.clan_async_challenges set status='expired' where id=p_challenge_id;
    v_c.status:='expired';
  end if;
  if v_c.status='open' and v_p.status='accepted' then
    update public.clan_async_challenge_participants set started_at=coalesce(started_at,v_now)
      where challenge_id=p_challenge_id and user_id=v_user returning * into v_p;
    while v_p.current_position<=v_c.question_count and v_p.completed_at is null loop
      v_elapsed:=floor(extract(epoch from(v_now-v_p.started_at))*1000)::integer
        -((v_p.current_position-1)*v_c.per_question_seconds*1000);
      if v_elapsed<v_c.per_question_seconds*1000 then exit; end if;
      select question_id into v_qid from public.clan_async_challenge_questions
        where challenge_id=p_challenge_id and position=v_p.current_position;
      insert into public.clan_async_challenge_answers(
        challenge_id,user_id,question_id,selected_option_id,is_correct,response_time_ms,answered_at)
      values(p_challenge_id,v_user,v_qid,null,false,v_c.per_question_seconds*1000,v_now)
      on conflict do nothing;
      update public.clan_async_challenge_participants
      set current_position=current_position+1,total_time_ms=total_time_ms+v_c.per_question_seconds*1000
      where challenge_id=p_challenge_id and user_id=v_user returning * into v_p;
    end loop;
    if v_p.current_position>v_c.question_count and v_p.completed_at is null then
      update public.clan_async_challenge_participants set status='completed',completed_at=v_now
      where challenge_id=p_challenge_id and user_id=v_user returning * into v_p;
    end if;
  end if;
  if v_c.status='open' and v_p.status='accepted' and v_p.completed_at is null and v_p.started_at is not null then
    select aq.question_id,q.prompt_fa into v_qid,v_prompt
    from public.clan_async_challenge_questions aq join public.questions q on q.id=aq.question_id
    where aq.challenge_id=p_challenge_id and aq.position=v_p.current_position;
    select jsonb_agg(jsonb_build_object('id',o.id,'text_fa',o.text_fa) order by o.option_key)
      into v_options from public.question_options o where o.question_id=v_qid;
    v_elapsed:=greatest(0,floor(extract(epoch from(v_now-v_p.started_at))*1000)::integer
      -((v_p.current_position-1)*v_c.per_question_seconds*1000));
    v_remaining:=greatest(0,v_c.per_question_seconds-ceil(v_elapsed/1000.0)::integer);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'user_id',p.user_id,'display_name',coalesce(pr.display_name,pr.username,'بازیکن'),
    'avatar_path',pr.avatar_path,'role',p.role,'status',p.status,
    'score',p.score,'correct_answers',p.correct_answers,'total_time_ms',p.total_time_ms,
    'completed_at',p.completed_at
  ) order by p.score desc,p.correct_answers desc,p.total_time_ms asc), '[]'::jsonb)
  into v_members
  from public.clan_async_challenge_participants p
  join public.profiles pr on pr.user_id=p.user_id
  where p.challenge_id=p_challenge_id;
  return jsonb_build_object(
    'id',v_c.id,'clan_id',v_c.clan_id,'creator_user_id',v_c.creator_user_id,
    'status',v_c.status,'expires_at',v_c.expires_at,'question_count',v_c.question_count,
    'per_question_seconds',v_c.per_question_seconds,'my_status',v_p.status,
    'my_attempt',jsonb_build_object('current_position',v_p.current_position,'score',v_p.score,
      'correct_answers',v_p.correct_answers,'total_time_ms',v_p.total_time_ms,'completed_at',v_p.completed_at),
    'question',case when v_prompt is null then null else jsonb_build_object(
      'id',v_qid,'position',v_p.current_position,'prompt_fa',v_prompt,
      'options',coalesce(v_options,'[]'::jsonb),'remaining_seconds',v_remaining) end,
    'participants',v_members
  );
end;
$function$;
