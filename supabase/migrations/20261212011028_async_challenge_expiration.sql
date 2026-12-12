-- Expire both pending and accepted challenges after their seven-day lifetime.
create or replace function private.get_async_challenge_state(p_challenge_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_me uuid:=auth.uid(); v_c public.async_challenges%rowtype; v_a public.async_challenge_attempts%rowtype;
 v_now timestamptz:=clock_timestamp(); v_qid uuid; v_prompt text; v_options jsonb; v_elapsed integer; v_remaining integer;
 v_opponent uuid; v_opponent_attempt jsonb; v_my jsonb; v_results jsonb;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_c from public.async_challenges where id=p_challenge_id for update;
 if not found then raise exception 'Challenge not found' using errcode='P0002'; end if;
 if v_me not in(v_c.challenger_user_id,v_c.challenged_user_id) then raise exception 'Not a challenge participant' using errcode='42501'; end if;
 if v_c.status in('pending','accepted') and v_c.expires_at<=v_now then update public.async_challenges set status='expired' where id=p_challenge_id; v_c.status:='expired'; end if;
 v_opponent:=case when v_me=v_c.challenger_user_id then v_c.challenged_user_id else v_c.challenger_user_id end;
 if v_c.status='accepted' then
  insert into public.async_challenge_attempts(challenge_id,user_id) values(p_challenge_id,v_me) on conflict do nothing;
  select * into v_a from public.async_challenge_attempts where challenge_id=p_challenge_id and user_id=v_me for update;
  while v_a.current_position<=v_c.question_count and v_a.completed_at is null loop
   v_elapsed:=floor(extract(epoch from(v_now-v_a.started_at))*1000)::integer-((v_a.current_position-1)*v_c.per_question_seconds*1000);
   if v_elapsed<v_c.per_question_seconds*1000 then exit; end if;
   select question_id into v_qid from public.async_challenge_questions where challenge_id=p_challenge_id and position=v_a.current_position;
   insert into public.async_challenge_answers(challenge_id,user_id,question_id,selected_option_id,is_correct,response_time_ms,answered_at)
    values(p_challenge_id,v_me,v_qid,null,false,v_c.per_question_seconds*1000,v_now) on conflict do nothing;
   update public.async_challenge_attempts set current_position=current_position+1,total_time_ms=total_time_ms+v_c.per_question_seconds*1000
    where challenge_id=p_challenge_id and user_id=v_me returning * into v_a;
  end loop;
  if v_a.current_position>v_c.question_count and v_a.completed_at is null then
   update public.async_challenge_attempts set completed_at=v_now where challenge_id=p_challenge_id and user_id=v_me returning * into v_a;
  end if;
  if v_a.completed_at is not null and exists(select 1 from public.async_challenge_attempts where challenge_id=p_challenge_id and user_id=v_opponent and completed_at is not null) then
   update public.async_challenges set status='completed',completed_at=coalesce(completed_at,v_now) where id=p_challenge_id returning * into v_c;
  end if;
 end if;
 select to_jsonb(a) into v_my from public.async_challenge_attempts a where a.challenge_id=p_challenge_id and a.user_id=v_me;
 select jsonb_build_object('user_id',a.user_id,'score',a.score,'correct_answers',a.correct_answers,'completed_at',a.completed_at)
  into v_opponent_attempt from public.async_challenge_attempts a where a.challenge_id=p_challenge_id and a.user_id=v_opponent;
 if v_c.status='completed' then
  select jsonb_agg(jsonb_build_object('user_id',a.user_id,'score',a.score,'correct_answers',a.correct_answers,'total_time_ms',a.total_time_ms,'completed_at',a.completed_at)
   order by a.score desc,a.correct_answers desc,a.total_time_ms asc) into v_results from public.async_challenge_attempts a where a.challenge_id=p_challenge_id;
 end if;
 if v_c.status='accepted' and v_a.completed_at is null then
  select aq.question_id,q.prompt_fa into v_qid,v_prompt from public.async_challenge_questions aq join public.questions q on q.id=aq.question_id
   where aq.challenge_id=p_challenge_id and aq.position=v_a.current_position;
  select jsonb_agg(jsonb_build_object('id',o.id,'text_fa',o.text_fa) order by o.option_key) into v_options
   from public.question_options o where o.question_id=v_qid;
  v_elapsed:=greatest(0,floor(extract(epoch from(v_now-v_a.started_at))*1000)::integer-((v_a.current_position-1)*v_c.per_question_seconds*1000));
  v_remaining:=greatest(0,v_c.per_question_seconds-ceil(v_elapsed/1000.0)::integer);
 end if;
 return jsonb_build_object('id',v_c.id,'status',v_c.status,'challenger_user_id',v_c.challenger_user_id,'challenged_user_id',v_c.challenged_user_id,
  'question_count',v_c.question_count,'per_question_seconds',v_c.per_question_seconds,'expires_at',v_c.expires_at,
  'my_attempt',v_my,'opponent_attempt',v_opponent_attempt,'results',v_results,
  'question',case when v_prompt is null then null else jsonb_build_object('id',v_qid,'position',v_a.current_position,'prompt_fa',v_prompt,
   'options',coalesce(v_options,'[]'::jsonb),'remaining_seconds',v_remaining) end);
end; $$;

create or replace function private.submit_async_challenge_answer(p_challenge_id uuid,p_question_id uuid,p_option_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_me uuid:=auth.uid(); v_c public.async_challenges%rowtype; v_a public.async_challenge_attempts%rowtype;
 v_correct boolean; v_elapsed integer; v_points integer:=0; v_now timestamptz:=clock_timestamp(); v_opponent uuid;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_c from public.async_challenges where id=p_challenge_id for update;
 if not found or v_c.status<>'accepted' then raise exception 'Challenge is not active' using errcode='55000'; end if;
 if v_c.expires_at<=v_now then
  update public.async_challenges set status='expired' where id=p_challenge_id;
  raise exception 'Challenge has expired' using errcode='57014';
 end if;
 if v_me not in(v_c.challenger_user_id,v_c.challenged_user_id) then raise exception 'Not a challenge participant' using errcode='42501'; end if;
 select * into v_a from public.async_challenge_attempts where challenge_id=p_challenge_id and user_id=v_me for update;
 if not found or v_a.completed_at is not null or v_a.current_position>v_c.question_count then raise exception 'Attempt is not active' using errcode='55000'; end if;
 if not exists(select 1 from public.async_challenge_questions where challenge_id=p_challenge_id and question_id=p_question_id and position=v_a.current_position) then
  raise exception 'Question is not the active question' using errcode='22023';
 end if;
 if p_option_id is null or not exists(select 1 from public.question_options where id=p_option_id and question_id=p_question_id) then
  raise exception 'Invalid answer option' using errcode='22023';
 end if;
 v_elapsed:=greatest(0,floor(extract(epoch from(v_now-v_a.started_at))*1000)::integer-((v_a.current_position-1)*v_c.per_question_seconds*1000));
 if v_elapsed>=v_c.per_question_seconds*1000 then raise exception 'Time for this question has expired. Refresh the challenge state.' using errcode='57014'; end if;
 select is_correct into v_correct from public.question_options where id=p_option_id and question_id=p_question_id;
 if v_correct then v_points:=100+floor(((v_c.per_question_seconds*1000-v_elapsed)::numeric/(v_c.per_question_seconds*1000))*50)::integer; end if;
 insert into public.async_challenge_answers(challenge_id,user_id,question_id,selected_option_id,is_correct,response_time_ms)
 values(p_challenge_id,v_me,p_question_id,p_option_id,v_correct,v_elapsed);
 update public.async_challenge_attempts set current_position=current_position+1,score=score+v_points,
  correct_answers=correct_answers+(case when v_correct then 1 else 0 end),total_time_ms=total_time_ms+v_elapsed,
  completed_at=case when current_position+1>v_c.question_count then v_now else null end
 where challenge_id=p_challenge_id and user_id=v_me returning * into v_a;
 v_opponent:=case when v_me=v_c.challenger_user_id then v_c.challenged_user_id else v_c.challenger_user_id end;
 if v_a.completed_at is not null and exists(select 1 from public.async_challenge_attempts where challenge_id=p_challenge_id and user_id=v_opponent and completed_at is not null) then
  update public.async_challenges set status='completed',completed_at=v_now where id=p_challenge_id;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload) values
   (v_c.challenger_user_id,'async_challenge_completed','نتیجه چالش آماده شد','هر دو بازیکن چالش را به پایان رساندند. نتیجه را ببین.',jsonb_build_object('async_challenge_id',p_challenge_id)),
   (v_c.challenged_user_id,'async_challenge_completed','نتیجه چالش آماده شد','هر دو بازیکن چالش را به پایان رساندند. نتیجه را ببین.',jsonb_build_object('async_challenge_id',p_challenge_id));
 end if;
 return jsonb_build_object('accepted',true,'points_awarded',v_points,'current_position',v_a.current_position,'completed',v_a.completed_at is not null);
end; $$;
