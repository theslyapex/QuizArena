-- Question provenance and server-authoritative duel engine.
alter table public.questions add column if not exists reviewed_at timestamptz, add column if not exists reviewed_by text, add column if not exists review_notes text;
alter table public.matches add column if not exists per_question_seconds smallint not null default 15;
alter table public.match_players add column if not exists is_ready boolean not null default false;

do $$ begin
 if not exists(select 1 from pg_constraint where conname='matches_per_question_seconds_check' and conrelid='public.matches'::regclass) then
  alter table public.matches add constraint matches_per_question_seconds_check check(per_question_seconds between 5 and 60);
 end if;
end $$;

create table if not exists public.knowledge_sources (
 id uuid primary key default gen_random_uuid(),
 publisher text not null,
 domain text not null unique,
 trust_level text not null check(trust_level in ('primary','secondary')),
 description text not null default '',
 is_active boolean not null default true,
 created_at timestamptz not null default now()
);
create table if not exists public.question_sources (
 id uuid primary key default gen_random_uuid(),
 question_id uuid not null references public.questions(id) on delete cascade,
 knowledge_source_id uuid not null references public.knowledge_sources(id),
 source_url text not null,
 supporting_excerpt text not null,
 supports_answer boolean not null default true,
 checked_at timestamptz not null default now(),
 created_at timestamptz not null default now(),
 constraint question_sources_excerpt_length check(char_length(supporting_excerpt) between 12 and 700),
 constraint question_sources_https check(source_url ~ '^https://')
);
create index if not exists question_sources_question_idx on public.question_sources(question_id);
create index if not exists question_sources_source_idx on public.question_sources(knowledge_source_id);
create unique index if not exists question_sources_unique_evidence on public.question_sources(question_id,knowledge_source_id,source_url);
alter table public.knowledge_sources enable row level security;
alter table public.question_sources enable row level security;
revoke all on public.knowledge_sources from anon,authenticated;
revoke all on public.question_sources from anon,authenticated;
insert into public.knowledge_sources(publisher,domain,trust_level,description) values
 ('NASA','nasa.gov','primary','وب‌سایت رسمی سازمان ملی هوانوردی و فضایی ایالات متحده'),
 ('NASA Science','science.nasa.gov','primary','مرجع علمی رسمی ناسا درباره زمین و منظومه شمسی')
on conflict(domain) do update set publisher=excluded.publisher,trust_level=excluded.trust_level,description=excluded.description,is_active=true;

CREATE OR REPLACE FUNCTION private.validate_question_source_domain()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_domain text; v_approved_domain text;
begin
  v_domain := split_part(regexp_replace(lower(new.source_url), '^https://', ''), '/', 1);
  select domain into v_approved_domain
  from public.knowledge_sources
  where id = new.knowledge_source_id and is_active = true;
  if v_approved_domain is null then
    raise exception 'Source is not approved or is inactive' using errcode = '23514';
  end if;
  if v_domain <> v_approved_domain and v_domain not like '%.' || v_approved_domain then
    raise exception 'Source URL host does not match the approved source registry' using errcode = '23514';
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION private.guard_question_publication()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_option_count integer; v_correct_count integer; v_primary_source_count integer;
begin
  if tg_op='UPDATE' and old.status='published' and (
    new.prompt_fa is distinct from old.prompt_fa or
    new.explanation_fa is distinct from old.explanation_fa or
    new.category_id is distinct from old.category_id or
    new.difficulty is distinct from old.difficulty or
    new.content_version is distinct from old.content_version
  ) then
    raise exception 'Published question content is immutable; create a new version instead' using errcode='55000';
  end if;
  if new.status='published' then
    if new.reviewed_at is null or nullif(btrim(new.reviewed_by),'') is null then
      raise exception 'A published question requires editorial review metadata' using errcode='23514';
    end if;
    if char_length(btrim(new.explanation_fa))<20 then
      raise exception 'A published question requires a useful explanation' using errcode='23514';
    end if;
    select count(*),count(*) filter(where is_correct)
      into v_option_count,v_correct_count
    from public.question_options where question_id=new.id;
    if v_option_count<>4 or v_correct_count<>1 then
      raise exception 'A published question must have exactly four options and exactly one correct answer' using errcode='23514';
    end if;
    select count(*) into v_primary_source_count
    from public.question_sources qs
    join public.knowledge_sources ks on ks.id=qs.knowledge_source_id
    where qs.question_id=new.id and qs.supports_answer=true
      and ks.trust_level='primary' and ks.is_active=true;
    if v_primary_source_count<1 then
      raise exception 'A published question requires at least one approved primary source supporting its answer' using errcode='23514';
    end if;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION private.guard_published_question_options()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_question_id uuid;
begin
  if tg_op='DELETE' then v_question_id:=old.question_id; else v_question_id:=new.question_id; end if;
  if exists(select 1 from public.questions q where q.id=v_question_id and q.status='published') then
    raise exception 'Options of a published question are immutable; create a new question version' using errcode='55000';
  end if;
  if tg_op='DELETE' then return old; else return new; end if;
end;
$function$;
CREATE OR REPLACE FUNCTION private.guard_published_question_sources()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_question_id uuid;
begin
  if tg_op='DELETE' then v_question_id:=old.question_id; else v_question_id:=old.question_id; end if;
  if tg_op in ('UPDATE','DELETE') and exists(
    select 1 from public.questions q where q.id=v_question_id and q.status='published'
  ) then
    raise exception 'Evidence attached to a published question is immutable' using errcode='55000';
  end if;
  if tg_op='DELETE' then return old; else return new; end if;
end;
$function$;
CREATE OR REPLACE FUNCTION private.set_match_ready(p_match_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid := auth.uid();
  v_match public.matches%rowtype;
  v_ready_count integer;
  v_player_count integer;
  v_question_count integer;
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;

  select * into v_match from public.matches
  where id=p_match_id and mode='duel'
  for update;
  if not found then raise exception 'Match not found' using errcode='P0002'; end if;
  if v_match.status <> 'waiting' then
    return v_match.status;
  end if;

  update public.match_players
  set is_ready=true
  where match_id=p_match_id and user_id=v_me;
  if not found then raise exception 'You are not a participant in this match' using errcode='42501'; end if;

  select count(*), count(*) filter(where is_ready)
    into v_player_count,v_ready_count
  from public.match_players where match_id=p_match_id;

  if v_player_count <> 2 then
    raise exception 'A duel requires exactly two players' using errcode='23514';
  end if;

  if v_ready_count = v_player_count then
    select count(*) into v_question_count
    from public.questions q
    where q.status='published'
      and exists (
        select 1 from public.question_sources qs
        join public.knowledge_sources ks on ks.id=qs.knowledge_source_id
        where qs.question_id=q.id and qs.supports_answer=true
          and ks.trust_level='primary' and ks.is_active=true
      );

    if v_question_count < v_match.question_count then
      raise exception 'Not enough verified published questions to start this match'
        using errcode='55000';
    end if;

    insert into public.match_questions(match_id,question_id,"position",question_version)
    select p_match_id, picked.id, picked.pos, picked.content_version
    from (
      select q.id,q.content_version,
        row_number() over(order by random())::smallint as pos
      from public.questions q
      where q.status='published'
        and exists (
          select 1 from public.question_sources qs
          join public.knowledge_sources ks on ks.id=qs.knowledge_source_id
          where qs.question_id=q.id and qs.supports_answer=true
            and ks.trust_level='primary' and ks.is_active=true
        )
      order by random()
      limit v_match.question_count
    ) picked;

    update public.matches
    set status='countdown',
        starts_at=clock_timestamp()+interval '3 seconds',
        ends_at=clock_timestamp()+interval '3 seconds'
          + (v_match.question_count * v_match.per_question_seconds) * interval '1 second'
    where id=p_match_id;
    return 'countdown';
  end if;

  return 'waiting';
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
CREATE OR REPLACE FUNCTION public.set_match_ready(p_match_id uuid)
 RETURNS text
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select private.set_match_ready(p_match_id); $function$;
CREATE OR REPLACE FUNCTION public.submit_match_answer(p_match_id uuid, p_question_id uuid, p_selected_option_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select private.submit_match_answer(p_match_id,p_question_id,p_selected_option_id); $function$;
CREATE OR REPLACE FUNCTION public.get_match_state(p_match_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select private.get_match_state(p_match_id); $function$;

drop trigger if exists question_sources_validate_domain on public.question_sources;
create trigger question_sources_validate_domain before insert or update on public.question_sources for each row execute function private.validate_question_source_domain();
drop trigger if exists questions_publication_guard on public.questions;
create trigger questions_publication_guard before insert or update on public.questions for each row execute function private.guard_question_publication();
drop trigger if exists question_options_publication_guard on public.question_options;
create trigger question_options_publication_guard before insert or update or delete on public.question_options for each row execute function private.guard_published_question_options();
drop trigger if exists question_sources_publication_guard on public.question_sources;
create trigger question_sources_publication_guard before update or delete on public.question_sources for each row execute function private.guard_published_question_sources();

revoke all on function private.validate_question_source_domain() from public,anon,authenticated;
revoke all on function private.guard_question_publication() from public,anon,authenticated;
revoke all on function private.guard_published_question_options() from public,anon,authenticated;
revoke all on function private.guard_published_question_sources() from public,anon,authenticated;
revoke all on function private.set_match_ready(uuid) from public,anon,authenticated;
revoke all on function private.submit_match_answer(uuid,uuid,uuid) from public,anon,authenticated;
revoke all on function private.get_match_state(uuid) from public,anon,authenticated;
grant execute on function private.set_match_ready(uuid) to authenticated;
grant execute on function private.submit_match_answer(uuid,uuid,uuid) to authenticated;
grant execute on function private.get_match_state(uuid) to authenticated;
revoke all on function public.set_match_ready(uuid) from public,anon;
revoke all on function public.submit_match_answer(uuid,uuid,uuid) from public,anon;
revoke all on function public.get_match_state(uuid) from public,anon;
grant execute on function public.set_match_ready(uuid) to authenticated;
grant execute on function public.submit_match_answer(uuid,uuid,uuid) to authenticated;
grant execute on function public.get_match_state(uuid) to authenticated;
do $$ begin
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='matches') then alter publication supabase_realtime add table public.matches; end if;
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='match_players') then alter publication supabase_realtime add table public.match_players; end if;
end $$;
