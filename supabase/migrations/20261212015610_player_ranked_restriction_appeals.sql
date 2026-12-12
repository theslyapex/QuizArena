create table if not exists private.player_match_restriction_appeals (
 id uuid primary key default gen_random_uuid(),
 restriction_id uuid not null references private.player_match_restrictions(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 reason text not null,
 evidence text not null default '',
 status text not null default 'pending' check(status in ('pending','reviewing','accepted','rejected')),
 decision_notes text not null default '',
 reviewed_by uuid references auth.users(id),
 reviewed_at timestamptz,
 created_at timestamptz not null default clock_timestamp(),
 check(char_length(btrim(reason)) between 20 and 2000),
 check(char_length(evidence)<=4000),
 check(char_length(decision_notes)<=2000)
);
create unique index if not exists player_match_restriction_appeals_one_per_restriction on private.player_match_restriction_appeals(restriction_id);
create index if not exists player_match_restriction_appeals_queue_idx on private.player_match_restriction_appeals(status,created_at desc) where status in ('pending','reviewing');
alter table private.player_match_restriction_appeals enable row level security;
revoke all on private.player_match_restriction_appeals from public,anon,authenticated;

create or replace function private.get_my_match_discipline()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_me uuid:=auth.uid(); v_rows jsonb;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.starts_at desc),'[]'::jsonb) into v_rows
 from (select r.id,r.starts_at,r.ends_at,r.reason,r.revoked_at,r.created_at,
  a.id as appeal_id,a.reason as appeal_reason,a.evidence as appeal_evidence,a.status as appeal_status,
  a.decision_notes,a.reviewed_at,a.created_at as appeal_created_at
  from private.player_match_restrictions r left join private.player_match_restriction_appeals a on a.restriction_id=r.id
  where r.user_id=v_me order by r.starts_at desc limit 30) x;
 return jsonb_build_object('restrictions',v_rows);
end; $$;

create or replace function private.submit_match_restriction_appeal(p_restriction_id uuid,p_reason text,p_evidence text default '')
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_me uuid:=auth.uid(); v_id uuid;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if char_length(btrim(coalesce(p_reason,''))) not between 20 and 2000 then raise exception 'Appeal reason must contain 20 to 2000 characters' using errcode='22023'; end if;
 if char_length(coalesce(p_evidence,''))>4000 then raise exception 'Appeal evidence is too long' using errcode='22001'; end if;
 if not exists(select 1 from private.player_match_restrictions where id=p_restriction_id and user_id=v_me and revoked_at is null and ends_at>clock_timestamp()) then
  raise exception 'No active restriction can be appealed' using errcode='55000';
 end if;
 insert into private.player_match_restriction_appeals(restriction_id,user_id,reason,evidence)
 values(p_restriction_id,v_me,btrim(p_reason),coalesce(p_evidence,'')) returning id into v_id;
 return v_id;
exception when unique_violation then raise exception 'An appeal has already been submitted for this restriction' using errcode='23505';
end; $$;

create or replace function private.review_player_match_appeal(p_appeal_id uuid,p_status text,p_decision_notes text default '')
returns void language plpgsql security definer set search_path=''
as $$
declare v_appeal private.player_match_restriction_appeals%rowtype;
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 if p_status not in ('reviewing','accepted','rejected') then raise exception 'Invalid appeal decision' using errcode='22023'; end if;
 if char_length(coalesce(p_decision_notes,''))>2000 then raise exception 'Decision notes are too long' using errcode='22001'; end if;
 select * into v_appeal from private.player_match_restriction_appeals where id=p_appeal_id for update;
 if not found then raise exception 'Appeal not found' using errcode='P0002'; end if;
 if v_appeal.status in ('accepted','rejected') then raise exception 'Appeal has already received a final decision' using errcode='55000'; end if;
 update private.player_match_restriction_appeals set status=p_status,decision_notes=left(coalesce(p_decision_notes,''),2000),
  reviewed_by=auth.uid(),reviewed_at=clock_timestamp() where id=p_appeal_id;
 if p_status='accepted' then
  update private.player_match_restrictions set revoked_at=coalesce(revoked_at,clock_timestamp()),revoked_by=auth.uid()
  where id=v_appeal.restriction_id and user_id=v_appeal.user_id;
 end if;
end; $$;

create or replace function public.get_my_match_discipline()
returns jsonb language sql security invoker set search_path='' as $$ select private.get_my_match_discipline(); $$;
create or replace function public.submit_match_restriction_appeal(p_restriction_id uuid,p_reason text,p_evidence text default '')
returns uuid language sql security invoker set search_path='' as $$ select private.submit_match_restriction_appeal(p_restriction_id,p_reason,p_evidence); $$;
create or replace function public.review_player_match_appeal(p_appeal_id uuid,p_status text,p_decision_notes text default '')
returns void language sql security invoker set search_path='' as $$ select private.review_player_match_appeal(p_appeal_id,p_status,p_decision_notes); $$;
revoke all on function public.get_my_match_discipline(),public.submit_match_restriction_appeal(uuid,text,text),public.review_player_match_appeal(uuid,text,text) from public,anon;
grant execute on function public.get_my_match_discipline(),public.submit_match_restriction_appeal(uuid,text,text),public.review_player_match_appeal(uuid,text,text) to authenticated;
revoke all on function private.get_my_match_discipline(),private.submit_match_restriction_appeal(uuid,text,text),private.review_player_match_appeal(uuid,text,text) from public,anon;
grant execute on function private.get_my_match_discipline(),private.submit_match_restriction_appeal(uuid,text,text),private.review_player_match_appeal(uuid,text,text) to authenticated;

create or replace function private.get_match_integrity_overview()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_events jsonb; v_reports jsonb; v_restrictions jsonb; v_appeals jsonb;
begin
 if auth.uid() is null or not private.is_match_moderator() then raise exception 'Moderator access required' using errcode='42501'; end if;
 select coalesce(jsonb_agg(to_jsonb(e) order by e.created_at desc),'[]'::jsonb) into v_events from
 (select id,match_id,event_type,severity,subject_user_id,related_user_id,evidence,review_status,review_notes,created_at from private.match_integrity_events where review_status in ('open','reviewing') order by created_at desc limit 100) e;
 select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]'::jsonb) into v_reports from
 (select id,reporter_id,reported_user_id,match_id,reason,details,status,created_at from public.user_reports where status in ('open','reviewing') order by created_at desc limit 100) r;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.ends_at desc),'[]'::jsonb) into v_restrictions from
 (select id,user_id,starts_at,ends_at,reason,created_at from private.player_match_restrictions where revoked_at is null and ends_at>clock_timestamp() order by ends_at desc limit 100) x;
 select coalesce(jsonb_agg(to_jsonb(a) order by a.created_at desc),'[]'::jsonb) into v_appeals from
 (select id,restriction_id,user_id,reason,evidence,status,decision_notes,created_at from private.player_match_restriction_appeals where status in ('pending','reviewing') order by created_at desc limit 100) a;
 return jsonb_build_object('events',v_events,'reports',v_reports,'restrictions',v_restrictions,'appeals',v_appeals);
end; $$;