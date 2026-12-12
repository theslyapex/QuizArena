-- Free Practice: a non-ranked mode for secondary-source draft questions.
-- Rewards are issued only by trusted database functions and are capped at 50 coins per Tehran day.

create table if not exists private.free_practice_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category_id uuid references public.question_categories(id),
  question_count smallint not null check (question_count between 1 and 20),
  status text not null default 'in_progress' check (status in ('in_progress','completed','abandoned')),
  correct_answers smallint not null default 0 check (correct_answers >= 0),
  answered_questions smallint not null default 0 check (answered_questions >= 0),
  earned_coins bigint not null default 0 check (earned_coins >= 0),
  started_at timestamptz not null default now(),
  completed_at timestamptz
);

create table if not exists private.free_practice_session_questions (
  session_id uuid not null references private.free_practice_sessions(id) on delete cascade,
  question_id uuid not null references public.questions(id),
  question_version integer not null,
  position smallint not null check (position between 1 and 20),
  primary key (session_id, question_id),
  unique (session_id, position)
);

create table if not exists private.free_practice_answers (
  session_id uuid not null,
  question_id uuid not null,
  selected_option_id uuid not null references public.question_options(id),
  is_correct boolean not null,
  response_time_ms integer not null default 0 check (response_time_ms between 0 and 300000),
  answered_at timestamptz not null default now(),
  primary key (session_id, question_id),
  foreign key (session_id, question_id)
    references private.free_practice_session_questions(session_id, question_id) on delete cascade
);

alter table private.free_practice_sessions enable row level security;
alter table private.free_practice_session_questions enable row level security;
alter table private.free_practice_answers enable row level security;
revoke all on private.free_practice_sessions, private.free_practice_session_questions,
  private.free_practice_answers from public, anon, authenticated;

create index if not exists free_practice_sessions_user_started_idx
  on private.free_practice_sessions(user_id, started_at desc);
create index if not exists free_practice_sessions_category_idx
  on private.free_practice_sessions(category_id) where category_id is not null;
create index if not exists free_practice_answers_selected_option_idx
  on private.free_practice_answers(selected_option_id);

create table if not exists private.free_practice_question_rewards (
  user_id uuid not null references auth.users(id) on delete cascade,
  question_id uuid not null references public.questions(id),
  reward_date date not null,
  session_id uuid not null references private.free_practice_sessions(id) on delete cascade,
  coins_awarded smallint not null default 1 check (coins_awarded=1),
  created_at timestamptz not null default now(),
  primary key(user_id,question_id,reward_date)
);
alter table private.free_practice_question_rewards enable row level security;
revoke all on private.free_practice_question_rewards from public,anon,authenticated;
create index if not exists free_practice_question_rewards_user_date_idx
  on private.free_practice_question_rewards(user_id,reward_date desc);
create index if not exists free_practice_question_rewards_question_idx
  on private.free_practice_question_rewards(question_id);
create index if not exists free_practice_question_rewards_session_idx
  on private.free_practice_question_rewards(session_id);

alter table public.wallet_transactions
  drop constraint if exists wallet_transactions_reason_check;
alter table public.wallet_transactions
  add constraint wallet_transactions_reason_check
  check (reason = any (array[
    'match_reward'::text,'mission_reward'::text,'purchase'::text,
    'admin_adjustment'::text,'refund'::text,'season_reward'::text,
    'free_practice_reward'::text
  ]));

create or replace function private.start_free_practice(
  p_category_id uuid default null,
  p_question_count integer default 10
)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_user uuid:=auth.uid();
  v_session uuid;
  v_inserted integer;
  v_questions jsonb;
  v_category_name text;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if p_question_count<1 or p_question_count>20 then
    raise exception 'Question count must be between 1 and 20' using errcode='22023';
  end if;
  if p_category_id is not null and not exists(
    select 1 from public.question_categories c where c.id=p_category_id and c.is_active
  ) then raise exception 'Category not found or inactive' using errcode='P0002'; end if;

  insert into private.free_practice_sessions(user_id,category_id,question_count)
  values(v_user,p_category_id,p_question_count) returning id into v_session;

  with candidates as (
    select q.id,q.content_version,
      row_number() over(order by random())::smallint as position
    from public.questions q
    where q.status='draft'
      and q.source_url like 'https://fa.wikipedia.org/%'
      and (p_category_id is null or q.category_id=p_category_id)
      and exists(select 1 from public.question_categories c where c.id=q.category_id and c.is_active)
      and (select count(*) from public.question_options o where o.question_id=q.id)=4
      and (select count(*) from public.question_options o where o.question_id=q.id and o.is_correct)=1
    order by random()
    limit p_question_count
  )
  insert into private.free_practice_session_questions(session_id,question_id,question_version,position)
  select v_session,id,content_version,position from candidates;

  get diagnostics v_inserted=row_count;
  if v_inserted=0 then
    delete from private.free_practice_sessions where id=v_session;
    raise exception 'No eligible practice questions found' using errcode='P0002';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'question_id',q.id,'position',sq.position,'prompt_fa',q.prompt_fa,'difficulty',q.difficulty,
    'options',(select jsonb_agg(jsonb_build_object('id',o.id,'text_fa',o.text_fa) order by random())
      from public.question_options o where o.question_id=q.id)
  ) order by sq.position),'[]'::jsonb)
  into v_questions
  from private.free_practice_session_questions sq
  join public.questions q on q.id=sq.question_id
  where sq.session_id=v_session;

  select c.title_fa into v_category_name from public.question_categories c where c.id=p_category_id;
  return jsonb_build_object('session_id',v_session,'question_count',v_inserted,
    'category_title',coalesce(v_category_name,'همه دسته‌ها'),'questions',v_questions);
end;
$function$;

create or replace function private.submit_free_practice_answer(
  p_session_id uuid,p_question_id uuid,p_selected_option_id uuid,p_response_time_ms integer default 0
)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_user uuid:=auth.uid();
  v_status text;
  v_existing private.free_practice_answers%rowtype;
  v_correct boolean;
  v_correct_option jsonb;
  v_explanation text;
  v_source_title text;
  v_source_url text;
  v_source_excerpt text;
  v_answered integer;
  v_correct_count integer;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  select s.status into v_status from private.free_practice_sessions s
    where s.id=p_session_id and s.user_id=v_user for update;
  if not found then raise exception 'Practice session not found' using errcode='P0002'; end if;
  if v_status<>'in_progress' then raise exception 'Practice session is not active' using errcode='55000'; end if;
  if not exists(select 1 from private.free_practice_session_questions sq
    where sq.session_id=p_session_id and sq.question_id=p_question_id) then
    raise exception 'Question does not belong to this session' using errcode='22023';
  end if;
  if not exists(select 1 from public.question_options o
    where o.id=p_selected_option_id and o.question_id=p_question_id) then
    raise exception 'Selected option does not belong to this question' using errcode='22023';
  end if;

  select * into v_existing from private.free_practice_answers a
    where a.session_id=p_session_id and a.question_id=p_question_id;
  if found then
    v_correct:=v_existing.is_correct;
  else
    select o.is_correct into v_correct from public.question_options o
      where o.id=p_selected_option_id and o.question_id=p_question_id;
    insert into private.free_practice_answers(
      session_id,question_id,selected_option_id,is_correct,response_time_ms
    ) values(p_session_id,p_question_id,p_selected_option_id,v_correct,
      least(300000,greatest(0,coalesce(p_response_time_ms,0))));
  end if;

  select jsonb_build_object('id',o.id,'text_fa',o.text_fa) into v_correct_option
    from public.question_options o where o.question_id=p_question_id and o.is_correct limit 1;
  select q.explanation_fa,q.source_title,q.source_url
    into v_explanation,v_source_title,v_source_url
    from public.questions q where q.id=p_question_id;
  select qs.supporting_excerpt into v_source_excerpt
    from public.question_sources qs
    where qs.question_id=p_question_id and qs.supports_answer=true
    order by qs.checked_at desc limit 1;
  select count(*),count(*) filter(where a.is_correct) into v_answered,v_correct_count
    from private.free_practice_answers a where a.session_id=p_session_id;
  update private.free_practice_sessions set answered_questions=v_answered,correct_answers=v_correct_count
    where id=p_session_id;

  return jsonb_build_object('is_correct',v_correct,'correct_option',v_correct_option,
    'explanation_fa',coalesce(v_explanation,''),'source_title',v_source_title,
    'source_url',v_source_url,'source_excerpt',coalesce(v_source_excerpt,''),
    'answered_questions',v_answered,'correct_answers',v_correct_count);
end;
$function$;

create or replace function private.complete_free_practice(p_session_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_user uuid:=auth.uid();
  v_session private.free_practice_sessions%rowtype;
  v_correct integer;
  v_answered integer;
  v_today date;
  v_day_start timestamptz;
  v_earned_today bigint;
  v_reward bigint;
  v_remaining bigint;
  v_tx_id uuid;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  select * into v_session from private.free_practice_sessions s
    where s.id=p_session_id and s.user_id=v_user for update;
  if not found then raise exception 'Practice session not found' using errcode='P0002'; end if;

  select count(*),count(*) filter(where a.is_correct) into v_answered,v_correct
    from private.free_practice_answers a where a.session_id=p_session_id;
  if v_session.status='completed' then
    return jsonb_build_object('success',true,'already_completed',true,
      'correct_answers',v_correct,'answered_questions',v_answered,
      'question_count',v_session.question_count,'earned_coins',v_session.earned_coins);
  end if;
  if v_session.status<>'in_progress' then
    raise exception 'Practice session cannot be completed' using errcode='55000';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('free_practice_reward:'||v_user::text,0));
  v_today:=(now() at time zone 'Asia/Tehran')::date;
  v_day_start:=v_today::timestamp at time zone 'Asia/Tehran';
  select coalesce(sum(t.amount),0) into v_earned_today
    from public.wallet_transactions t
    where t.user_id=v_user and t.currency='coins'
      and t.reason='free_practice_reward' and t.created_at>=v_day_start;
  v_remaining:=greatest(0,50-v_earned_today);

  if v_remaining>0 then
    with eligible as (
      select a.question_id
      from private.free_practice_answers a
      where a.session_id=p_session_id and a.is_correct
        and not exists (
          select 1 from private.free_practice_question_rewards r
          where r.user_id=v_user and r.question_id=a.question_id and r.reward_date=v_today
        )
      order by a.answered_at,a.question_id
      limit v_remaining
    ),
    awarded as (
      insert into private.free_practice_question_rewards(user_id,question_id,reward_date,session_id)
      select v_user,e.question_id,v_today,p_session_id from eligible e
      on conflict(user_id,question_id,reward_date) do nothing
      returning question_id
    )
    select count(*) into v_reward from awarded;
  else
    v_reward:=0;
  end if;

  if v_reward>0 then
    insert into public.wallet_transactions(
      user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata
    ) values(v_user,'coins',v_reward,'free_practice_reward','free_practice',p_session_id,
      'free-practice:'||p_session_id::text,
      jsonb_build_object('correct_answers',v_correct,'date_tehran',v_today,
        'unique_questions_rewarded',v_reward))
    on conflict(idempotency_key) do nothing returning id into v_tx_id;
    if v_tx_id is not null then
      update public.wallets set coins=coins+v_reward,updated_at=now() where user_id=v_user;
      if not found then raise exception 'Wallet not found' using errcode='P0002'; end if;
    else
      v_reward:=0;
    end if;
  end if;

  update private.free_practice_sessions set status='completed',completed_at=now(),
    answered_questions=v_answered,correct_answers=v_correct,earned_coins=v_reward
    where id=p_session_id;
  return jsonb_build_object('success',true,'already_completed',false,
    'correct_answers',v_correct,'answered_questions',v_answered,'question_count',v_session.question_count,
    'earned_coins',v_reward,'daily_coin_cap',50,'earned_today',v_earned_today+v_reward,
    'remaining_today',greatest(0,50-v_earned_today-v_reward));
end;
$function$;

create or replace function private.get_free_practice_overview()
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_user uuid:=auth.uid();
  v_day_start timestamptz;
  v_earned_today bigint;
  v_categories jsonb;
  v_sessions bigint;
  v_correct bigint;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  v_day_start:=((now() at time zone 'Asia/Tehran')::date)::timestamp at time zone 'Asia/Tehran';
  select coalesce(sum(t.amount),0) into v_earned_today
    from public.wallet_transactions t where t.user_id=v_user and t.currency='coins'
      and t.reason='free_practice_reward' and t.created_at>=v_day_start;
  select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'title_fa',c.title_fa,
    'question_count',x.question_count) order by c.sort_order,c.title_fa),'[]'::jsonb)
    into v_categories
    from public.question_categories c
    join lateral (
      select count(*)::integer question_count from public.questions q
      where q.category_id=c.id and q.status='draft' and q.source_url like 'https://fa.wikipedia.org/%'
        and (select count(*) from public.question_options o where o.question_id=q.id)=4
        and (select count(*) from public.question_options o where o.question_id=q.id and o.is_correct)=1
    ) x on x.question_count>0
    where c.is_active=true;
  select count(*),coalesce(sum(s.correct_answers),0) into v_sessions,v_correct
    from private.free_practice_sessions s where s.user_id=v_user and s.status='completed';
  return jsonb_build_object('categories',v_categories,'daily_coin_cap',50,
    'earned_today',v_earned_today,'remaining_today',greatest(0,50-v_earned_today),
    'total_sessions',v_sessions,'total_correct',v_correct);
end;
$function$;

create or replace function public.start_free_practice(p_category_id uuid default null,p_question_count integer default 10)
returns jsonb language sql security invoker set search_path=''
as $$ select private.start_free_practice(p_category_id,p_question_count); $$;

create or replace function public.submit_free_practice_answer(
  p_session_id uuid,p_question_id uuid,p_selected_option_id uuid,p_response_time_ms integer default 0
)
returns jsonb language sql security invoker set search_path=''
as $$ select private.submit_free_practice_answer(p_session_id,p_question_id,p_selected_option_id,p_response_time_ms); $$;

create or replace function public.complete_free_practice(p_session_id uuid)
returns jsonb language sql security invoker set search_path=''
as $$ select private.complete_free_practice(p_session_id); $$;

create or replace function public.get_free_practice_overview()
returns jsonb language sql security invoker set search_path=''
as $$ select private.get_free_practice_overview(); $$;

revoke all on function private.start_free_practice(uuid,integer) from public,anon,authenticated;
revoke all on function private.submit_free_practice_answer(uuid,uuid,uuid,integer) from public,anon,authenticated;
revoke all on function private.complete_free_practice(uuid) from public,anon,authenticated;
revoke all on function private.get_free_practice_overview() from public,anon,authenticated;
grant execute on function private.start_free_practice(uuid,integer) to authenticated;
grant execute on function private.submit_free_practice_answer(uuid,uuid,uuid,integer) to authenticated;
grant execute on function private.complete_free_practice(uuid) to authenticated;
grant execute on function private.get_free_practice_overview() to authenticated;

revoke all on function public.start_free_practice(uuid,integer) from public,anon;
revoke all on function public.submit_free_practice_answer(uuid,uuid,uuid,integer) from public,anon;
revoke all on function public.complete_free_practice(uuid) from public,anon;
revoke all on function public.get_free_practice_overview() from public,anon;
grant execute on function public.start_free_practice(uuid,integer) to authenticated;
grant execute on function public.submit_free_practice_answer(uuid,uuid,uuid,integer) to authenticated;
grant execute on function public.complete_free_practice(uuid) to authenticated;
grant execute on function public.get_free_practice_overview() to authenticated;
