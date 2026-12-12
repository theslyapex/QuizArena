-- Use int4 RPC arguments so Flutter/PostgREST numeric JSON arguments resolve consistently.
drop function if exists public.create_battle_room(smallint,smallint,smallint);
drop function if exists private.create_battle_room(smallint,smallint,smallint);

create or replace function private.create_battle_room(
  p_max_players integer default 8,
  p_question_count integer default 10,
  p_per_question_seconds integer default 15
)
returns jsonb language plpgsql security definer set search_path=''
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
    into v_room_code from generate_series(1,6);
    exit when not exists(select 1 from public.matches where room_code=v_room_code);
    if v_attempt >= 10 then
      raise exception 'Could not allocate a room code; try again' using errcode='23505';
    end if;
  end loop;

  insert into public.matches(
    mode,status,created_by,question_count,per_question_seconds,room_code,max_players
  )
  values(
    'battle','waiting',v_me,p_question_count::smallint,
    p_per_question_seconds::smallint,v_room_code,p_max_players::smallint
  )
  returning id into v_match_id;

  insert into public.match_players(match_id,user_id,seat)
  values(v_match_id,v_me,1);

  return jsonb_build_object(
    'match_id',v_match_id,'room_code',v_room_code,
    'max_players',p_max_players,'player_count',1
  );
end;
$function$;

create or replace function public.create_battle_room(
  p_max_players integer default 8,
  p_question_count integer default 10,
  p_per_question_seconds integer default 15
)
returns jsonb language sql set search_path=''
as $function$ select private.create_battle_room(p_max_players,p_question_count,p_per_question_seconds); $function$;

revoke all on function private.create_battle_room(integer,integer,integer) from public,anon,authenticated;
grant execute on function private.create_battle_room(integer,integer,integer) to authenticated;
revoke all on function public.create_battle_room(integer,integer,integer) from public,anon;
grant execute on function public.create_battle_room(integer,integer,integer) to authenticated;
