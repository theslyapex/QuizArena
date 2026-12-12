-- Integrity signals are review evidence, never automatic proof of cheating.
create table if not exists private.match_integrity_events (
 id uuid primary key default gen_random_uuid(),
 match_id uuid not null references public.matches(id) on delete cascade,
 event_type text not null check(event_type in ('repeat_opponent_pair','possible_result_farming','unusually_fast_answers','repeated_timeouts')),
 severity text not null check(severity in ('low','medium','high')),
 subject_user_id uuid references auth.users(id) on delete set null,
 related_user_id uuid references auth.users(id) on delete set null,
 evidence jsonb not null default '{}'::jsonb,
 review_status text not null default 'open' check(review_status in ('open','reviewing','confirmed','dismissed')),
 review_notes text, reviewed_by uuid references auth.users(id) on delete set null,
 reviewed_at timestamptz, created_at timestamptz not null default clock_timestamp(),
 unique(match_id,event_type,subject_user_id)
);
create index if not exists match_integrity_events_open_idx on private.match_integrity_events(created_at desc) where review_status in ('open','reviewing');
create index if not exists match_integrity_events_subject_idx on private.match_integrity_events(subject_user_id,created_at desc);
create table if not exists private.player_match_restrictions (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 starts_at timestamptz not null default clock_timestamp(), ends_at timestamptz not null,
 reason text not null check(char_length(btrim(reason)) between 5 and 500),
 created_by uuid not null references auth.users(id), revoked_at timestamptz,
 revoked_by uuid references auth.users(id), created_at timestamptz not null default clock_timestamp(),
 check(ends_at>starts_at)
);
create index if not exists player_match_restrictions_active_idx on private.player_match_restrictions(user_id,ends_at desc) where revoked_at is null;
create table if not exists private.match_moderators (
 user_id uuid primary key references auth.users(id) on delete cascade, created_at timestamptz not null default clock_timestamp()
);
insert into private.match_moderators(user_id) values('b912fd18-0649-4083-a2ad-9954740da9fa') on conflict do nothing;
alter table private.match_integrity_events enable row level security;
alter table private.player_match_restrictions enable row level security;
alter table private.match_moderators enable row level security;
revoke all on private.match_integrity_events,private.player_match_restrictions,private.match_moderators from public,anon,authenticated;
alter table public.user_reports add column if not exists match_id uuid references public.matches(id) on delete set null;
create unique index if not exists user_reports_one_match_report_idx on public.user_reports(reporter_id,match_id,reported_user_id) where match_id is not null;

create or replace function private.audit_completed_ranked_match()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_players uuid[]; v_first uuid; v_second uuid; v_pair_matches integer:=0; v_same_winner integer:=0;
 v_player record; v_answered integer; v_fast_correct integer; v_unanswered integer;
begin
 if old.status='completed' or new.status<>'completed' or not new.is_ranked or new.mode<>'duel' then return new; end if;
 select array_agg(user_id order by user_id) into v_players from public.match_players where match_id=new.id;
 if coalesce(array_length(v_players,1),0)<>2 then return new; end if;
 v_first:=v_players[1]; v_second:=v_players[2];
 select count(*) into v_pair_matches from public.matches m
 where m.id<>new.id and m.is_ranked and m.mode='duel' and m.status='completed'
 and m.created_at>=clock_timestamp()-interval '24 hours'
 and exists(select 1 from public.match_players p where p.match_id=m.id and p.user_id=v_first)
 and exists(select 1 from public.match_players p where p.match_id=m.id and p.user_id=v_second);
 if v_pair_matches>=2 then
  insert into private.match_integrity_events(match_id,event_type,severity,subject_user_id,related_user_id,evidence)
  values(new.id,'repeat_opponent_pair','medium',v_first,v_second,jsonb_build_object('prior_ranked_matches_24h',v_pair_matches,'pair_user_ids',v_players))
  on conflict(match_id,event_type,subject_user_id) do nothing;
 end if;
 if new.winner_user_id is not null then
  select count(*) into v_same_winner from (
   select m.winner_user_id from public.matches m
   where m.id<>new.id and m.is_ranked and m.mode='duel' and m.status='completed'
   and m.created_at>=clock_timestamp()-interval '7 days'
   and exists(select 1 from public.match_players p where p.match_id=m.id and p.user_id=v_first)
   and exists(select 1 from public.match_players p where p.match_id=m.id and p.user_id=v_second)
   order by m.created_at desc limit 5
  ) recent where recent.winner_user_id=new.winner_user_id;
  if v_same_winner>=4 then
   insert into private.match_integrity_events(match_id,event_type,severity,subject_user_id,related_user_id,evidence)
   values(new.id,'possible_result_farming','high',new.winner_user_id,
    case when new.winner_user_id=v_first then v_second else v_first end,
    jsonb_build_object('same_winner_in_recent_pair_matches',v_same_winner,'winner_user_id',new.winner_user_id))
   on conflict(match_id,event_type,subject_user_id) do nothing;
  end if;
 end if;
 for v_player in select user_id from public.match_players where match_id=new.id loop
  select count(*),count(*) filter(where is_correct and response_time_ms<=800)
   into v_answered,v_fast_correct from public.match_answers where match_id=new.id and user_id=v_player.user_id;
  if v_answered>=5 and v_fast_correct::numeric/v_answered>=0.8 then
   insert into private.match_integrity_events(match_id,event_type,severity,subject_user_id,evidence)
   values(new.id,'unusually_fast_answers','medium',v_player.user_id,jsonb_build_object('answered',v_answered,'correct_under_800ms',v_fast_correct))
   on conflict(match_id,event_type,subject_user_id) do nothing;
  end if;
  v_unanswered:=greatest(0,new.question_count-v_answered);
  if v_unanswered>=ceil(new.question_count*0.6) then
   insert into private.match_integrity_events(match_id,event_type,severity,subject_user_id,evidence)
   values(new.id,'repeated_timeouts','low',v_player.user_id,jsonb_build_object('answered',v_answered,'unanswered',v_unanswered,'question_count',new.question_count))
   on conflict(match_id,event_type,subject_user_id) do nothing;
  end if;
 end loop;
 return new;
end; $$;
drop trigger if exists matches_audit_ranked_integrity on public.matches;
create trigger matches_audit_ranked_integrity after update of status on public.matches
for each row when(new.status='completed' and old.status is distinct from new.status)
execute function private.audit_completed_ranked_match();
revoke all on function private.audit_completed_ranked_match() from public,anon,authenticated;

create or replace function private.guard_restricted_ranked_queue()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if new.status='waiting' and exists(select 1 from private.player_match_restrictions r
  where r.user_id=new.user_id and r.revoked_at is null and r.starts_at<=clock_timestamp() and r.ends_at>clock_timestamp()) then
  raise exception 'Ranked matchmaking is temporarily restricted for this account' using errcode='42501';
 end if;
 return new;
end; $$;
drop trigger if exists quick_queue_restriction_guard on private.quick_matchmaking_queue;
create trigger quick_queue_restriction_guard before insert or update of status on private.quick_matchmaking_queue
for each row execute function private.guard_restricted_ranked_queue();
revoke all on function private.guard_restricted_ranked_queue() from public,anon,authenticated;

create or replace function public.report_match_player(p_match_id uuid,p_reported_user_id uuid,p_reason text,p_details text default '')
returns uuid language plpgsql security invoker set search_path=''
as $$
declare v_me uuid:=auth.uid(); v_report_id uuid;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if p_reported_user_id=v_me then raise exception 'You cannot report yourself' using errcode='22023'; end if;
 if p_reason not in ('cheating','abuse','spam','inappropriate_content','other') then raise exception 'Invalid report reason' using errcode='22023'; end if;
 if char_length(coalesce(p_details,''))>1000 then raise exception 'Report details are too long' using errcode='22001'; end if;
 if not exists(select 1 from public.matches where id=p_match_id and status='completed') then raise exception 'Only completed matches can be reported' using errcode='55000'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me)
 or not exists(select 1 from public.match_players where match_id=p_match_id and user_id=p_reported_user_id) then
  raise exception 'Both users must be participants in this match' using errcode='42501';
 end if;
 insert into public.user_reports(reporter_id,reported_user_id,match_id,reason,details,status)
 values(v_me,p_reported_user_id,p_match_id,p_reason,left(coalesce(p_details,''),1000),'open') returning id into v_report_id;
 return v_report_id;
exception when unique_violation then raise exception 'You have already reported this player for this match' using errcode='23505';
end; $$;
revoke all on function public.report_match_player(uuid,uuid,text,text) from public,anon;
grant execute on function public.report_match_player(uuid,uuid,text,text) to authenticated;

create or replace function private.is_match_moderator()
returns boolean language sql stable security definer set search_path=''
as $$ select exists(select 1 from private.match_moderators where user_id=auth.uid()); $$;
revoke all on function private.is_match_moderator() from public,anon,authenticated;

create or replace function public.get_match_integrity_overview()
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_events jsonb; v_reports jsonb; v_restrictions jsonb;
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 select coalesce(jsonb_agg(to_jsonb(e) order by e.created_at desc),'[]'::jsonb) into v_events from
 (select id,match_id,event_type,severity,subject_user_id,related_user_id,evidence,review_status,review_notes,created_at from private.match_integrity_events where review_status in ('open','reviewing') order by created_at desc limit 100) e;
 select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]'::jsonb) into v_reports from
 (select id,reporter_id,reported_user_id,match_id,reason,details,status,created_at from public.user_reports where status in ('open','reviewing') order by created_at desc limit 100) r;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.ends_at desc),'[]'::jsonb) into v_restrictions from
 (select id,user_id,starts_at,ends_at,reason,created_at from private.player_match_restrictions where revoked_at is null and ends_at>clock_timestamp() order by ends_at desc limit 100) x;
 return jsonb_build_object('events',v_events,'reports',v_reports,'restrictions',v_restrictions);
end; $$;
revoke all on function public.get_match_integrity_overview() from public,anon;
grant execute on function public.get_match_integrity_overview() to authenticated;

create or replace function public.set_player_match_restriction(p_user_id uuid,p_duration_hours integer,p_reason text)
returns uuid language plpgsql security invoker set search_path=''
as $$
declare v_me uuid:=auth.uid(); v_id uuid;
begin
 if v_me is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 if p_duration_hours not between 1 and 720 then raise exception 'Restriction duration must be between 1 and 720 hours' using errcode='22023'; end if;
 if char_length(btrim(coalesce(p_reason,''))) not between 5 and 500 then raise exception 'A reason is required' using errcode='22023'; end if;
 if p_user_id=v_me then raise exception 'Cannot restrict your own account' using errcode='22023'; end if;
 insert into private.player_match_restrictions(user_id,ends_at,reason,created_by)
 values(p_user_id,clock_timestamp()+make_interval(hours=>p_duration_hours),btrim(p_reason),v_me) returning id into v_id;
 return v_id;
end; $$;
revoke all on function public.set_player_match_restriction(uuid,integer,text) from public,anon;
grant execute on function public.set_player_match_restriction(uuid,integer,text) to authenticated;

create or replace function public.review_match_integrity_event(p_event_id uuid,p_status text,p_notes text default '')
returns void language plpgsql security invoker set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 if p_status not in ('reviewing','confirmed','dismissed') then raise exception 'Invalid review status' using errcode='22023'; end if;
 update private.match_integrity_events set review_status=p_status,review_notes=left(coalesce(p_notes,''),1000),reviewed_by=auth.uid(),reviewed_at=clock_timestamp() where id=p_event_id;
 if not found then raise exception 'Integrity event not found' using errcode='P0002'; end if;
end; $$;
revoke all on function public.review_match_integrity_event(uuid,text,text) from public,anon;
grant execute on function public.review_match_integrity_event(uuid,text,text) to authenticated;

create or replace function public.revoke_player_match_restriction(p_restriction_id uuid)
returns void language plpgsql security invoker set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 update private.player_match_restrictions set revoked_at=clock_timestamp(),revoked_by=auth.uid() where id=p_restriction_id and revoked_at is null;
 if not found then raise exception 'Active restriction not found' using errcode='P0002'; end if;
end; $$;
revoke all on function public.revoke_player_match_restriction(uuid) from public,anon;
grant execute on function public.revoke_player_match_restriction(uuid) to authenticated;
