create table if not exists private.clan_message_reports (
  id uuid primary key default gen_random_uuid(),
  message_id uuid references public.clan_messages(id) on delete set null,
  clan_id uuid not null references private.clans(id) on delete cascade,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reported_user_id uuid not null references auth.users(id) on delete cascade,
  message_body_snapshot text not null,
  message_created_at timestamptz not null,
  reason text not null check (reason in ('spam','abuse','harassment','inappropriate_content','hate_speech','threats','other')),
  details text not null default '' check (char_length(details) <= 1000),
  status text not null default 'open' check (status in ('open','reviewing','resolved','dismissed')),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  decision_notes text,
  created_at timestamptz not null default now(),
  unique(message_id,reporter_id)
);
create index if not exists clan_message_reports_status_created_idx on private.clan_message_reports(status,created_at desc);
create index if not exists clan_message_reports_target_idx on private.clan_message_reports(reported_user_id,created_at desc);

create table if not exists private.account_suspensions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  issued_by uuid not null references auth.users(id),
  report_id uuid references private.clan_message_reports(id) on delete set null,
  reason text not null check (char_length(btrim(reason)) between 5 and 1000),
  duration_days integer,
  starts_at timestamptz not null default now(),
  ends_at timestamptz,
  is_permanent boolean not null default false,
  revoked_at timestamptz,
  revoked_by uuid references auth.users(id),
  revocation_note text,
  created_at timestamptz not null default now(),
  check ((is_permanent and duration_days is null and ends_at is null) or
         (not is_permanent and duration_days in (1,3,7,30,365) and ends_at is not null))
);
create index if not exists account_suspensions_user_active_idx on private.account_suspensions(user_id,ends_at desc)
where revoked_at is null;

alter table private.clan_message_reports enable row level security;
alter table private.account_suspensions enable row level security;
revoke all on private.clan_message_reports from anon, authenticated;
revoke all on private.account_suspensions from anon, authenticated;

create or replace function private.get_clan_moderation_overview()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_result jsonb;
begin
 if not private.is_question_admin() then
   raise exception 'Clan moderation administrator access required' using errcode='42501';
 end if;
 select jsonb_build_object(
   'open_reports',(select count(*) from private.clan_message_reports where status='open'),
   'reviewing_reports',(select count(*) from private.clan_message_reports where status='reviewing'),
   'resolved_reports',(select count(*) from private.clan_message_reports where status='resolved'),
   'active_suspensions',(select count(*) from private.account_suspensions where revoked_at is null and (is_permanent or ends_at>now()))
 ) into v_result;
 return v_result;
end $$;

create or replace function public.get_clan_moderation_overview()
returns jsonb language sql stable set search_path=''
as $$ select private.get_clan_moderation_overview(); $$;

create or replace function private.get_clan_message_reports(
 p_status text default 'open', p_limit integer default 50, p_offset integer default 0
) returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_rows jsonb;
begin
 if not private.is_question_admin() then
   raise exception 'Clan moderation administrator access required' using errcode='42501';
 end if;
 if p_status not in ('all','open','reviewing','resolved','dismissed') then
   raise exception 'Invalid report status' using errcode='22023';
 end if;
 select coalesce(jsonb_agg(x.item order by x.created_at desc),'[]'::jsonb) into v_rows
 from (
   select r.created_at,jsonb_build_object(
    'id',r.id,'message_id',r.message_id,'clan_id',r.clan_id,
    'reporter_id',r.reporter_id,'reported_user_id',r.reported_user_id,
    'message_body',r.message_body_snapshot,'message_created_at',r.message_created_at,
    'reason',r.reason,'details',r.details,'status',r.status,'created_at',r.created_at,
    'reviewed_at',r.reviewed_at,'decision_notes',r.decision_notes,
    'clan_name',c.name,'clan_tag',c.tag,
    'reporter_name',coalesce(rp.display_name,rp.username,'بازیکن'),
    'reported_name',coalesce(tp.display_name,tp.username,'بازیکن'),
    'active_suspension',exists(select 1 from private.account_suspensions s
       where s.user_id=r.reported_user_id and s.revoked_at is null
       and (s.is_permanent or s.ends_at>now()))
   ) item
   from private.clan_message_reports r
   join private.clans c on c.id=r.clan_id
   left join public.profiles rp on rp.user_id=r.reporter_id
   left join public.profiles tp on tp.user_id=r.reported_user_id
   where p_status='all' or r.status=p_status
   order by r.created_at desc
   limit greatest(1,least(coalesce(p_limit,50),100)) offset greatest(0,coalesce(p_offset,0))
 ) x;
 return v_rows;
end $$;

create or replace function public.get_clan_message_reports(
 p_status text default 'open', p_limit integer default 50, p_offset integer default 0
) returns jsonb language sql security invoker set search_path=''
as $$ select private.get_clan_message_reports(p_status,p_limit,p_offset); $$;

create or replace function private.submit_clan_message_report(
 p_message_id uuid, p_reason text, p_details text default ''
) returns uuid language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_msg public.clan_messages%rowtype; v_id uuid;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='42501'; end if;
 if p_reason not in ('spam','abuse','harassment','inappropriate_content','hate_speech','threats','other') then
   raise exception 'Invalid report reason' using errcode='22023';
 end if;
 if char_length(coalesce(p_details,''))>1000 then raise exception 'Details too long' using errcode='22023'; end if;
 select * into v_msg from public.clan_messages where id=p_message_id;
 if not found or v_msg.message_type='system_event' or v_msg.deleted_at is not null then
   raise exception 'Message is not reportable' using errcode='55000';
 end if;
 if v_msg.sender_id=v_user then raise exception 'Cannot report your own message' using errcode='42501'; end if;
 if not private.is_active_clan_member(v_msg.clan_id,v_user) then
   raise exception 'Active clan membership required' using errcode='42501';
 end if;
 if not private.is_active_clan_member(v_msg.clan_id,v_msg.sender_id) then
   raise exception 'Message author is no longer an active clan member' using errcode='55000';
 end if;
 insert into private.clan_message_reports(
   message_id,clan_id,reporter_id,reported_user_id,message_body_snapshot,message_created_at,reason,details
 ) values (
   v_msg.id,v_msg.clan_id,v_user,v_msg.sender_id,v_msg.body,v_msg.created_at,p_reason,btrim(coalesce(p_details,''))
 ) returning id into v_id;
 return v_id;
exception when unique_violation then
 raise exception 'You have already reported this message' using errcode='23505';
end $$;

create or replace function public.submit_clan_message_report(
 p_message_id uuid, p_reason text, p_details text default ''
) returns uuid language sql security invoker set search_path=''
as $$ select private.submit_clan_message_report(p_message_id,p_reason,p_details); $$;

create or replace function private.set_clan_message_report_status(
 p_report_id uuid,p_status text,p_notes text default ''
) returns void language plpgsql security definer set search_path=''
as $$
begin
 if not private.is_question_admin() then
   raise exception 'Clan moderation administrator access required' using errcode='42501';
 end if;
 if p_status not in ('reviewing','resolved','dismissed') then
   raise exception 'Invalid report status' using errcode='22023';
 end if;
 update private.clan_message_reports
 set status=p_status,reviewed_by=auth.uid(),reviewed_at=now(),decision_notes=nullif(btrim(coalesce(p_notes,'')),'')
 where id=p_report_id;
 if not found then raise exception 'Report not found' using errcode='P0002'; end if;
end $$;

create or replace function public.set_clan_message_report_status(
 p_report_id uuid,p_status text,p_notes text default ''
) returns void language sql security invoker set search_path=''
as $$ select private.set_clan_message_report_status(p_report_id,p_status,p_notes); $$;

create or replace function private.suspend_account_from_clan_report(
 p_report_id uuid,p_duration_days integer,p_reason text
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_report private.clan_message_reports%rowtype; v_end timestamptz; v_id uuid; v_permanent boolean;
begin
 if not private.is_question_admin() then
   raise exception 'Clan moderation administrator access required' using errcode='42501';
 end if;
 if p_duration_days is not null and p_duration_days not in (1,3,7,30,365) then
   raise exception 'Invalid suspension duration' using errcode='22023';
 end if;
 if char_length(btrim(coalesce(p_reason,'')))<5 or char_length(p_reason)>1000 then
   raise exception 'A suspension reason of 5-1000 characters is required' using errcode='22023';
 end if;
 select * into v_report from private.clan_message_reports where id=p_report_id for update;
 if not found then raise exception 'Report not found' using errcode='P0002'; end if;
 if v_report.reported_user_id=auth.uid() then raise exception 'Cannot suspend yourself' using errcode='42501'; end if;
 v_permanent:=p_duration_days is null;
 v_end:=case when v_permanent then null else now()+make_interval(days=>p_duration_days) end;
 insert into private.account_suspensions(user_id,issued_by,report_id,reason,duration_days,ends_at,is_permanent)
 values(v_report.reported_user_id,auth.uid(),v_report.id,btrim(p_reason),p_duration_days,v_end,v_permanent)
 returning id into v_id;
 update auth.users set banned_until=case when v_permanent then now()+interval '100 years' else v_end end
 where id=v_report.reported_user_id;
 delete from auth.sessions where user_id=v_report.reported_user_id;
 update private.clan_message_reports set status='resolved',reviewed_by=auth.uid(),reviewed_at=now(),
   decision_notes='محدودیت حساب اعمال شد: '||case when v_permanent then 'دائم' else p_duration_days::text||' روز' end
 where id=p_report_id;
 return jsonb_build_object('success',true,'suspension_id',v_id,'ends_at',v_end,'is_permanent',v_permanent);
end $$;

create or replace function public.suspend_account_from_clan_report(
 p_report_id uuid,p_duration_days integer,p_reason text
) returns jsonb language sql security invoker set search_path=''
as $$ select private.suspend_account_from_clan_report(p_report_id,p_duration_days,p_reason); $$;

create or replace function private.get_my_account_suspension()
returns jsonb language sql stable security definer set search_path=''
as $$
 select coalesce((
   select jsonb_build_object('active',true,'reason',s.reason,'starts_at',s.starts_at,
     'ends_at',s.ends_at,'is_permanent',s.is_permanent)
   from private.account_suspensions s
   where s.user_id=auth.uid() and s.revoked_at is null
     and (s.is_permanent or s.ends_at>now())
   order by s.created_at desc limit 1
 ),jsonb_build_object('active',false))
$$;

create or replace function public.get_my_account_suspension()
returns jsonb language sql security invoker set search_path=''
as $$ select private.get_my_account_suspension(); $$;

revoke all on function private.get_clan_moderation_overview() from public,anon;
revoke all on function private.get_clan_message_reports(text,integer,integer) from public,anon;
revoke all on function private.submit_clan_message_report(uuid,text,text) from public,anon;
revoke all on function private.set_clan_message_report_status(uuid,text,text) from public,anon;
revoke all on function private.suspend_account_from_clan_report(uuid,integer,text) from public,anon;
revoke all on function private.get_my_account_suspension() from public,anon;
grant execute on function private.get_clan_moderation_overview() to authenticated;
grant execute on function private.get_clan_message_reports(text,integer,integer) to authenticated;
grant execute on function private.submit_clan_message_report(uuid,text,text) to authenticated;
grant execute on function private.set_clan_message_report_status(uuid,text,text) to authenticated;
grant execute on function private.suspend_account_from_clan_report(uuid,integer,text) to authenticated;
grant execute on function private.get_my_account_suspension() to authenticated;
grant execute on function public.get_clan_moderation_overview() to authenticated;
grant execute on function public.get_clan_message_reports(text,integer,integer) to authenticated;
grant execute on function public.submit_clan_message_report(uuid,text,text) to authenticated;
grant execute on function public.set_clan_message_report_status(uuid,text,text) to authenticated;
grant execute on function public.suspend_account_from_clan_report(uuid,integer,text) to authenticated;
grant execute on function public.get_my_account_suspension() to authenticated;
