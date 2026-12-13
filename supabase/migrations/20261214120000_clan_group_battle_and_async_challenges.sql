
create table if not exists public.clan_async_challenges (
  id uuid primary key default gen_random_uuid(),
  clan_id uuid not null references private.clans(id) on delete cascade,
  creator_user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'open' check(status in ('open','expired','cancelled')),
  question_count smallint not null default 10 check(question_count between 5 and 20),
  per_question_seconds smallint not null default 20 check(per_question_seconds between 10 and 60),
  expires_at timestamptz not null default(now()+interval '7 days'),
  created_at timestamptz not null default now()
);
create index if not exists clan_async_challenges_clan_created_idx on public.clan_async_challenges(clan_id,created_at desc);
create table if not exists public.clan_async_challenge_participants (
  challenge_id uuid not null references public.clan_async_challenges(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check(role in ('creator','member')),
  status text not null default 'invited' check(status in ('invited','accepted','declined','completed')),
  accepted_at timestamptz, started_at timestamptz, completed_at timestamptz,
  current_position smallint not null default 1, score integer not null default 0,
  correct_answers smallint not null default 0, total_time_ms integer not null default 0,
  primary key(challenge_id,user_id)
);
create index if not exists clan_async_challenge_participants_user_idx on public.clan_async_challenge_participants(user_id,status);
create table if not exists public.clan_async_challenge_questions (
  challenge_id uuid not null references public.clan_async_challenges(id) on delete cascade,
  question_id uuid not null references public.questions(id), position smallint not null,
  question_version integer not null, primary key(challenge_id,position), unique(challenge_id,question_id)
);
create table if not exists public.clan_async_challenge_answers (
  challenge_id uuid not null, user_id uuid not null, question_id uuid not null,
  selected_option_id uuid references public.question_options(id),
  is_correct boolean not null default false, response_time_ms integer not null,
  answered_at timestamptz not null default now(), primary key(challenge_id,user_id,question_id),
  foreign key(challenge_id,user_id) references public.clan_async_challenge_participants(challenge_id,user_id) on delete cascade,
  foreign key(challenge_id,question_id) references public.clan_async_challenge_questions(challenge_id,question_id)
);
alter table public.clan_async_challenges enable row level security;
alter table public.clan_async_challenge_participants enable row level security;
alter table public.clan_async_challenge_questions enable row level security;
alter table public.clan_async_challenge_answers enable row level security;
revoke all on public.clan_async_challenges,public.clan_async_challenge_participants,public.clan_async_challenge_questions,public.clan_async_challenge_answers from anon,authenticated;

create or replace function public.share_battle_room_to_clan(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $function$
declare v_user uuid:=auth.uid(); v_match public.matches%rowtype; v_clan_id uuid; v_clan_name text; v_exists boolean;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_match from public.matches where id=p_match_id for update;
 if not found or v_match.mode<>'battle' or v_match.status<>'waiting' or v_match.created_by<>v_user or v_match.room_code is null then
  raise exception 'Only the host can share an open battle room' using errcode='42501'; end if;
 select cm.clan_id,c.name into v_clan_id,v_clan_name from private.clan_members cm join private.clans c on c.id=cm.clan_id
 where cm.user_id=v_user and cm.left_at is null limit 1;
 if v_clan_id is null then raise exception 'Join a clan before sharing a room' using errcode='P0002'; end if;
 select exists(select 1 from public.clan_messages where clan_id=v_clan_id and event_type='battle_room_shared'
  and event_payload->>'match_id'=p_match_id::text) into v_exists;
 if not v_exists then
  insert into public.clan_messages(clan_id,sender_id,body,message_type,event_type,event_payload)
  values(v_clan_id,v_user,'اتاق نبرد گروهی جدید برای اعضای کلن آماده است. برای ورود به اتاق از دکمه زیر استفاده کنید.',
   'system_event','battle_room_shared',jsonb_build_object('match_id',p_match_id,'room_code',v_match.room_code,
   'max_players',v_match.max_players,'question_count',v_match.question_count,
   'per_question_seconds',v_match.per_question_seconds,'clan_name',v_clan_name));
 end if;
 return jsonb_build_object('success',true,'clan_id',v_clan_id,'clan_name',v_clan_name,
  'room_code',v_match.room_code,'already_shared',v_exists);
end;
$function$;

create or replace function public.create_clan_async_challenge(p_clan_id uuid)
returns uuid language plpgsql security definer set search_path='' as $function$
declare v_user uuid:=auth.uid(); v_id uuid; v_count integer; v_name text;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if not private.is_active_clan_member(p_clan_id,v_user) then raise exception 'You are not an active clan member' using errcode='42501'; end if;
 select count(*) into v_count from public.questions q where q.status='published' and exists(
  select 1 from public.question_sources qs join public.knowledge_sources ks on ks.id=qs.knowledge_source_id
  where qs.question_id=q.id and qs.supports_answer and ks.trust_level='primary' and ks.is_active);
 if v_count<10 then raise exception 'Not enough verified published questions' using errcode='55000'; end if;
 insert into public.clan_async_challenges(clan_id,creator_user_id) values(p_clan_id,v_user) returning id into v_id;
 insert into public.clan_async_challenge_questions(challenge_id,question_id,position,question_version)
 select v_id,x.id,x.pos,x.content_version from (
  select q.id,q.content_version,row_number() over(order by random())::smallint pos from public.questions q
  where q.status='published' and exists(
   select 1 from public.question_sources qs join public.knowledge_sources ks on ks.id=qs.knowledge_source_id
   where qs.question_id=q.id and qs.supports_answer and ks.trust_level='primary' and ks.is_active)
  order by random() limit 10) x;
 insert into public.clan_async_challenge_participants(challenge_id,user_id,role,status,accepted_at)
 select v_id,cm.user_id,case when cm.user_id=v_user then 'creator' else 'member' end,
  case when cm.user_id=v_user then 'accepted' else 'invited' end,case when cm.user_id=v_user then now() else null end
 from private.clan_members cm where cm.clan_id=p_clan_id and cm.left_at is null;
 select c.name into v_name from private.clans c where c.id=p_clan_id;
 insert into public.clan_messages(clan_id,sender_id,body,message_type,event_type,event_payload)
 values(p_clan_id,v_user,'یک چالش غیرهم‌زمان جدید برای اعضای کلن «'||coalesce(v_name,'')||'» منتشر شد. هر عضو می‌تواند در زمان دلخواه خود وارد رقابت شود.',
  'system_event','clan_async_challenge_created',jsonb_build_object('challenge_id',v_id,'clan_id',p_clan_id,
  'clan_name',v_name,'question_count',10,'per_question_seconds',20,'expires_at',now()+interval '7 days'));
 return v_id;
end;
$function$;

create or replace function public.respond_clan_async_challenge(p_challenge_id uuid,p_accept boolean)
returns boolean language plpgsql security definer set search_path='' as $function$
declare v_user uuid:=auth.uid(); v_row public.clan_async_challenges%rowtype; v_status text;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_row from public.clan_async_challenges where id=p_challenge_id for update;
 if not found then raise exception 'Challenge not found' using errcode='P0002'; end if;
 if not private.is_active_clan_member(v_row.clan_id,v_user) then raise exception 'Only active clan members can join' using errcode='42501'; end if;
 if v_row.status<>'open' or v_row.expires_at<=now() then raise exception 'This clan challenge has expired' using errcode='55000'; end if;
 update public.clan_async_challenge_participants set status=case when p_accept then 'accepted' else 'declined' end,
  accepted_at=case when p_accept then now() else null end
 where challenge_id=p_challenge_id and user_id=v_user and status='invited';
 if not found then
  select status into v_status from public.clan_async_challenge_participants where challenge_id=p_challenge_id and user_id=v_user;
  if v_status is null then raise exception 'You were not invited to this challenge' using errcode='42501'; end if;
  if v_status not in('accepted','completed') then raise exception 'Invitation is no longer available' using errcode='55000'; end if;
 end if;
 return p_accept;
end;
$function$;

create or replace function public.get_clan_async_challenge_state(p_challenge_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $function$
declare
 v_user uuid:=auth.uid(); v_c public.clan_async_challenges%rowtype; v_p public.clan_async_challenge_participants%rowtype;
 v_now timestamptz:=clock_timestamp(); v_qid uuid; v_prompt text; v_options jsonb; v_elapsed integer; v_remaining integer; v_members jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_c from public.clan_async_challenges where id=p_challenge_id;
 if not found then raise exception 'Challenge not found' using errcode='P0002'; end if;
 if not private.is_active_clan_member(v_c.clan_id,v_user) then raise exception 'Only active clan members can view this challenge' using errcode='42501'; end if;
 select * into v_p from public.clan_async_challenge_participants where challenge_id=p_challenge_id and user_id=v_user for update;
 if not found then raise exception 'You were not invited to this challenge' using errcode='42501'; end if;
 if v_c.status='open' and v_c.expires_at<=v_now then
  update public.clan_async_challenges set status='expired' where id=p_challenge_id; v_c.status:='expired'; end if;
 if v_p.status='accepted' then
  update public.clan_async_challenge_participants set started_at=coalesce(started_at,v_now)
   where challenge_id=p_challenge_id and user_id=v_user returning * into v_p;
  while v_p.current_position<=v_c.question_count and v_p.completed_at is null loop
   v_elapsed:=floor(extract(epoch from(v_now-v_p.started_at))*1000)::integer-((v_p.current_position-1)*v_c.per_question_seconds*1000);
   if v_elapsed<v_c.per_question_seconds*1000 then exit; end if;
   select question_id into v_qid from public.clan_async_challenge_questions where challenge_id=p_challenge_id and position=v_p.current_position;
   insert into public.clan_async_challenge_answers(challenge_id,user_id,question_id,selected_option_id,is_correct,response_time_ms,answered_at)
    values(p_challenge_id,v_user,v_qid,null,false,v_c.per_question_seconds*1000,v_now) on conflict do nothing;
   update public.clan_async_challenge_participants set current_position=current_position+1,total_time_ms=total_time_ms+v_c.per_question_seconds*1000
    where challenge_id=p_challenge_id and user_id=v_user returning * into v_p;
  end loop;
  if v_p.current_position>v_c.question_count and v_p.completed_at is null then
   update public.clan_async_challenge_participants set status='completed',completed_at=v_now
    where challenge_id=p_challenge_id and user_id=v_user returning * into v_p; end if;
 end if;
 if v_p.status='accepted' and v_p.completed_at is null and v_p.started_at is not null then
  select aq.question_id,q.prompt_fa into v_qid,v_prompt from public.clan_async_challenge_questions aq
   join public.questions q on q.id=aq.question_id where aq.challenge_id=p_challenge_id and aq.position=v_p.current_position;
  select jsonb_agg(jsonb_build_object('id',o.id,'text_fa',o.text_fa) order by o.option_key)
   into v_options from public.question_options o where o.question_id=v_qid;
  v_elapsed:=greatest(0,floor(extract(epoch from(v_now-v_p.started_at))*1000)::integer-((v_p.current_position-1)*v_c.per_question_seconds*1000));
  v_remaining:=greatest(0,v_c.per_question_seconds-ceil(v_elapsed/1000.0)::integer);
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('user_id',p.user_id,'display_name',coalesce(pr.display_name,pr.username,'بازیکن'),
  'avatar_path',pr.avatar_path,'role',p.role,'status',p.status,'score',p.score,'correct_answers',p.correct_answers,
  'total_time_ms',p.total_time_ms,'completed_at',p.completed_at)
  order by p.score desc,p.correct_answers desc,p.total_time_ms asc),'[]'::jsonb) into v_members
 from public.clan_async_challenge_participants p join public.profiles pr on pr.user_id=p.user_id where p.challenge_id=p_challenge_id;
 return jsonb_build_object('id',v_c.id,'clan_id',v_c.clan_id,'creator_user_id',v_c.creator_user_id,'status',v_c.status,
  'expires_at',v_c.expires_at,'question_count',v_c.question_count,'per_question_seconds',v_c.per_question_seconds,
  'my_status',v_p.status,'my_attempt',jsonb_build_object('current_position',v_p.current_position,'score',v_p.score,
  'correct_answers',v_p.correct_answers,'total_time_ms',v_p.total_time_ms,'completed_at',v_p.completed_at),
  'question',case when v_prompt is null then null else jsonb_build_object('id',v_qid,'position',v_p.current_position,
  'prompt_fa',v_prompt,'options',coalesce(v_options,'[]'::jsonb),'remaining_seconds',v_remaining) end,'participants',v_members);
end;
$function$;

create or replace function public.submit_clan_async_challenge_answer(p_challenge_id uuid,p_question_id uuid,p_option_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $function$
declare v_user uuid:=auth.uid(); v_c public.clan_async_challenges%rowtype; v_p public.clan_async_challenge_participants%rowtype;
 v_correct boolean; v_elapsed integer; v_points integer:=0; v_now timestamptz:=clock_timestamp();
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_c from public.clan_async_challenges where id=p_challenge_id for update;
 if not found or v_c.status<>'open' or v_c.expires_at<=v_now then raise exception 'Challenge is not active' using errcode='55000'; end if;
 if not private.is_active_clan_member(v_c.clan_id,v_user) then raise exception 'Only active clan members can play' using errcode='42501'; end if;
 select * into v_p from public.clan_async_challenge_participants where challenge_id=p_challenge_id and user_id=v_user for update;
 if not found or v_p.status<>'accepted' or v_p.completed_at is not null or v_p.started_at is null then
  raise exception 'Accept the invitation before playing' using errcode='55000'; end if;
 if not exists(select 1 from public.clan_async_challenge_questions where challenge_id=p_challenge_id and question_id=p_question_id and position=v_p.current_position) then
  raise exception 'Question is not active' using errcode='22023'; end if;
 if p_option_id is null or not exists(select 1 from public.question_options where id=p_option_id and question_id=p_question_id) then
  raise exception 'Invalid answer option' using errcode='22023'; end if;
 v_elapsed:=greatest(0,floor(extract(epoch from(v_now-v_p.started_at))*1000)::integer-((v_p.current_position-1)*v_c.per_question_seconds*1000));
 if v_elapsed>=v_c.per_question_seconds*1000 then raise exception 'Time for this question has expired. Refresh the challenge state.' using errcode='57014'; end if;
 select is_correct into v_correct from public.question_options where id=p_option_id;
 if v_correct then v_points:=100+floor(((v_c.per_question_seconds*1000-v_elapsed)::numeric/(v_c.per_question_seconds*1000))*50)::integer; end if;
 insert into public.clan_async_challenge_answers(challenge_id,user_id,question_id,selected_option_id,is_correct,response_time_ms)
 values(p_challenge_id,v_user,p_question_id,p_option_id,v_correct,v_elapsed);
 update public.clan_async_challenge_participants set current_position=current_position+1,score=score+v_points,
  correct_answers=correct_answers+(case when v_correct then 1 else 0 end),total_time_ms=total_time_ms+v_elapsed,
  status=case when current_position+1>v_c.question_count then 'completed' else 'accepted' end,
  completed_at=case when current_position+1>v_c.question_count then v_now else null end
 where challenge_id=p_challenge_id and user_id=v_user returning * into v_p;
 return jsonb_build_object('accepted',true,'points_awarded',v_points,'current_position',v_p.current_position,'completed',v_p.completed_at is not null);
end;
$function$;

revoke all on function public.share_battle_room_to_clan(uuid) from public,anon;
revoke all on function public.create_clan_async_challenge(uuid) from public,anon;
revoke all on function public.respond_clan_async_challenge(uuid,boolean) from public,anon;
revoke all on function public.get_clan_async_challenge_state(uuid) from public,anon;
revoke all on function public.submit_clan_async_challenge_answer(uuid,uuid,uuid) from public,anon;
grant execute on function public.share_battle_room_to_clan(uuid) to authenticated;
grant execute on function public.create_clan_async_challenge(uuid) to authenticated;
grant execute on function public.respond_clan_async_challenge(uuid,boolean) to authenticated;
grant execute on function public.get_clan_async_challenge_state(uuid) to authenticated;
grant execute on function public.submit_clan_async_challenge_answer(uuid,uuid,uuid) to authenticated;
