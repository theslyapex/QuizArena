-- Multiplayer Battle Mode: private room codes, 3-8 players and ranked server-authoritative results.
alter table public.matches
  add column if not exists room_code text,
  add column if not exists max_players smallint not null default 2;

do $$
begin
  if not exists (select 1 from pg_constraint where conname='matches_max_players_check' and conrelid='public.matches'::regclass) then
    alter table public.matches add constraint matches_max_players_check check (max_players between 2 and 8);
  end if;
  if not exists (select 1 from pg_constraint where conname='matches_room_code_format_check' and conrelid='public.matches'::regclass) then
    alter table public.matches add constraint matches_room_code_format_check
      check (room_code is null or room_code ~ '^[A-HJ-NP-Z2-9]{6}$');
  end if;
end $$;

create unique index if not exists matches_room_code_unique
  on public.matches(room_code) where room_code is not null;
create index if not exists matches_battle_waiting_created_idx
  on public.matches(created_at desc) where mode='battle' and status='waiting';

create or replace function private.create_battle_room(
  p_max_players smallint default 8,
  p_question_count smallint default 10,
  p_per_question_seconds smallint default 15
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_me uuid := auth.uid();
  v_match_id uuid;
  v_room_code text;
  v_attempt integer := 0;
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if p_max_players not between 3 and 8 then
    raise exception 'Battle rooms support 3 to 8 players' using errcode='22023';
  end if;
  if p_question_count not between 5 and 30 then
    raise exception 'Question count must be between 5 and 30' using errcode='22023';
  end if;
  if p_per_question_seconds not between 5 and 60 then
    raise exception 'Question timer must be between 5 and 60 seconds' using errcode='22023';
  end if;
  if exists (
    select 1 from public.match_players mp
    join public.matches m on m.id=mp.match_id
    where mp.user_id=v_me and m.status in ('waiting','countdown','in_progress')
  ) then
    raise exception 'You already have an active match' using errcode='55000';
  end if;

  loop
    v_attempt := v_attempt + 1;
    select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',
      floor(random()*32)::integer+1,1),'')
    into v_room_code
    from generate_series(1,6);
    exit when not exists(select 1 from public.matches where room_code=v_room_code);
    if v_attempt >= 10 then
      raise exception 'Could not allocate a room code; try again' using errcode='23505';
    end if;
  end loop;

  insert into public.matches(mode,status,created_by,question_count,per_question_seconds,room_code,max_players)
  values('battle','waiting',v_me,p_question_count,p_per_question_seconds,v_room_code,p_max_players)
  returning id into v_match_id;

  insert into public.match_players(match_id,user_id,seat)
  values(v_match_id,v_me,1);

  return jsonb_build_object(
    'match_id',v_match_id,
    'room_code',v_room_code,
    'max_players',p_max_players,
    'player_count',1
  );
end;
$function$;

create or replace function private.join_battle_room(p_room_code text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_me uuid := auth.uid();
  v_match public.matches%rowtype;
  v_seat smallint;
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if p_room_code is null or upper(btrim(p_room_code)) !~ '^[A-HJ-NP-Z2-9]{6}$' then
    raise exception 'Invalid room code' using errcode='22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(upper(btrim(p_room_code)),0));
  select * into v_match from public.matches
    where room_code=upper(btrim(p_room_code)) and mode='battle'
    for update;
  if not found then raise exception 'Battle room not found' using errcode='P0002'; end if;

  if exists(select 1 from public.match_players where match_id=v_match.id and user_id=v_me) then
    return v_match.id;
  end if;
  if v_match.status <> 'waiting' then
    raise exception 'This battle room is no longer accepting players' using errcode='55000';
  end if;
  if exists (
    select 1 from public.match_players mp
    join public.matches m on m.id=mp.match_id
    where mp.user_id=v_me and m.status in ('waiting','countdown','in_progress')
  ) then
    raise exception 'You already have an active match' using errcode='55000';
  end if;
  if (select count(*) from public.match_players where match_id=v_match.id) >= v_match.max_players then
    raise exception 'This battle room is full' using errcode='54000';
  end if;

  select seat into v_seat
  from generate_series(1,v_match.max_players) as seats(seat)
  where not exists(
    select 1 from public.match_players mp
    where mp.match_id=v_match.id and mp.seat=seats.seat
  )
  order by seat
  limit 1;

  insert into public.match_players(match_id,user_id,seat)
  values(v_match.id,v_me,v_seat);

  return v_match.id;
end;
$function$;

create or replace function private.leave_battle_room(p_match_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_me uuid := auth.uid();
  v_match public.matches%rowtype;
  v_deleted integer;
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
  select * into v_match from public.matches
    where id=p_match_id and mode='battle'
    for update;
  if not found then raise exception 'Battle room not found' using errcode='P0002'; end if;
  if v_match.status <> 'waiting' then
    raise exception 'You cannot leave after the battle has started' using errcode='55000';
  end if;
  if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me) then
    raise exception 'You are not in this room' using errcode='42501';
  end if;

  if v_match.created_by=v_me then
    update public.matches
      set status='cancelled',
          result_payload=jsonb_build_object('cancelled_at',clock_timestamp(),'reason','host_left')
      where id=p_match_id;
    return true;
  end if;

  delete from public.match_players where match_id=p_match_id and user_id=v_me;
  get diagnostics v_deleted=row_count;
  return v_deleted=1;
end;
$function$;

create or replace function private.set_match_ready(p_match_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_me uuid := auth.uid();
  v_match public.matches%rowtype;
  v_ready_count integer;
  v_player_count integer;
  v_question_count integer;
begin
  if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
  select * into v_match from public.matches
    where id=p_match_id and mode in ('duel','battle')
    for update;
  if not found then raise exception 'Match not found' using errcode='P0002'; end if;
  if v_match.status <> 'waiting' then return v_match.status; end if;

  update public.match_players set is_ready=true
    where match_id=p_match_id and user_id=v_me;
  if not found then raise exception 'You are not a participant in this match' using errcode='42501'; end if;

  select count(*),count(*) filter(where is_ready)
    into v_player_count,v_ready_count
  from public.match_players where match_id=p_match_id;

  if v_match.mode='duel' and v_player_count<>2 then
    raise exception 'A duel requires exactly two players' using errcode='23514';
  end if;
  if v_match.mode='battle' and (v_player_count<3 or v_player_count>v_match.max_players) then
    raise exception 'A battle requires at least three players' using errcode='23514';
  end if;

  if v_ready_count=v_player_count then
    select count(*) into v_question_count
    from public.questions q
    where q.status='published'
      and exists(
        select 1 from public.question_sources qs
        join public.knowledge_sources ks on ks.id=qs.knowledge_source_id
        where qs.question_id=q.id and qs.supports_answer=true
          and ks.trust_level='primary' and ks.is_active=true
      );
    if v_question_count<v_match.question_count then
      raise exception 'Not enough verified published questions to start this match' using errcode='55000';
    end if;

    insert into public.match_questions(match_id,question_id,"position",question_version)
    select p_match_id,picked.id,picked.pos,picked.content_version
    from (
      select q.id,q.content_version,
        row_number() over(order by random())::smallint as pos
      from public.questions q
      where q.status='published'
        and exists(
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
          +(v_match.question_count*v_match.per_question_seconds)*interval '1 second'
    where id=p_match_id;
    return 'countdown';
  end if;
  return 'waiting';
end;
$function$;

create or replace function private.submit_match_answer(
  p_match_id uuid,p_question_id uuid,p_selected_option_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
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
  if v_match.status<>'in_progress' then
    raise exception 'Match is not accepting answers' using errcode='55000';
  end if;

  v_position:=floor(extract(epoch from (v_now-v_match.starts_at))/v_match.per_question_seconds)::integer+1;
  if v_position<1 or v_position>v_match.question_count then
    raise exception 'Question time has ended' using errcode='57014';
  end if;
  if not exists(select 1 from public.match_questions where match_id=p_match_id and "position"=v_position and question_id=p_question_id) then
    raise exception 'This is not the active question' using errcode='22023';
  end if;
  if p_selected_option_id is null or not exists(
    select 1 from public.question_options
    where id=p_selected_option_id and question_id=p_question_id
  ) then raise exception 'Invalid answer option' using errcode='22023'; end if;

  v_question_start:=v_match.starts_at+((v_position-1)*v_match.per_question_seconds)*interval '1 second';
  v_elapsed_ms:=greatest(0,floor(extract(epoch from (v_now-v_question_start))*1000)::integer);
  if v_elapsed_ms>=v_match.per_question_seconds*1000 then
    raise exception 'Time for this question has expired' using errcode='57014';
  end if;

  select is_correct into v_is_correct from public.question_options
    where id=p_selected_option_id and question_id=p_question_id;
  if v_is_correct then
    v_points:=100+floor(((v_match.per_question_seconds*1000-v_elapsed_ms)::numeric
      /(v_match.per_question_seconds*1000))*50)::integer;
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

create or replace function private.get_match_state(p_match_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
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
      select user_id into v_winner from public.match_players where match_id=p_match_id
      order by score desc,correct_answers desc,response_time_ms asc,seat asc limit 1;
    end if;

    with ranked as (
      select user_id,rank() over(order by score desc,correct_answers desc,response_time_ms asc)::smallint as placement
      from public.match_players where match_id=p_match_id
    )
    update public.match_players mp set placement=ranked.placement
    from ranked where mp.match_id=p_match_id and mp.user_id=ranked.user_id;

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

create or replace function public.create_battle_room(
  p_max_players smallint default 8,
  p_question_count smallint default 10,
  p_per_question_seconds smallint default 15
)
returns jsonb language sql set search_path=''
as $function$ select private.create_battle_room(p_max_players,p_question_count,p_per_question_seconds); $function$;

create or replace function public.join_battle_room(p_room_code text)
returns uuid language sql set search_path=''
as $function$ select private.join_battle_room(p_room_code); $function$;

create or replace function public.leave_battle_room(p_match_id uuid)
returns boolean language sql set search_path=''
as $function$ select private.leave_battle_room(p_match_id); $function$;

revoke all on function private.create_battle_room(smallint,smallint,smallint) from public,anon,authenticated;
revoke all on function private.join_battle_room(text) from public,anon,authenticated;
revoke all on function private.leave_battle_room(uuid) from public,anon,authenticated;
revoke all on function private.set_match_ready(uuid) from public,anon,authenticated;
revoke all on function private.submit_match_answer(uuid,uuid,uuid) from public,anon,authenticated;
revoke all on function private.get_match_state(uuid) from public,anon,authenticated;
grant execute on function private.create_battle_room(smallint,smallint,smallint) to authenticated;
grant execute on function private.join_battle_room(text) to authenticated;
grant execute on function private.leave_battle_room(uuid) to authenticated;
grant execute on function private.set_match_ready(uuid) to authenticated;
grant execute on function private.submit_match_answer(uuid,uuid,uuid) to authenticated;
grant execute on function private.get_match_state(uuid) to authenticated;

revoke all on function public.create_battle_room(smallint,smallint,smallint) from public,anon;
revoke all on function public.join_battle_room(text) from public,anon;
revoke all on function public.leave_battle_room(uuid) from public,anon;
revoke all on function public.set_match_ready(uuid) from public,anon;
revoke all on function public.submit_match_answer(uuid,uuid,uuid) from public,anon;
revoke all on function public.get_match_state(uuid) from public,anon;
grant execute on function public.create_battle_room(smallint,smallint,smallint) to authenticated;
grant execute on function public.join_battle_room(text) to authenticated;
grant execute on function public.leave_battle_room(uuid) to authenticated;
grant execute on function public.set_match_ready(uuid) to authenticated;
grant execute on function public.submit_match_answer(uuid,uuid,uuid) to authenticated;
grant execute on function public.get_match_state(uuid) to authenticated;
