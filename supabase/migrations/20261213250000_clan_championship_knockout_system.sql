
create table if not exists private.clan_championships (
 id uuid primary key default gen_random_uuid(), championship_key text not null unique,
 title_fa text not null, description_fa text not null default '',
 capacity integer not null default 8 check(capacity=8),
 status text not null default 'registration' check(status in ('registration','in_progress','completed','cancelled')),
 champion_clan_id uuid references private.clans(id), runner_up_clan_id uuid references private.clans(id),
 created_at timestamptz not null default now(), started_at timestamptz, completed_at timestamptz
);
create unique index if not exists clan_championship_one_open_idx on private.clan_championships((status)) where status in ('registration','in_progress');
create table if not exists private.clan_championship_entries (
 championship_id uuid not null references private.clan_championships(id) on delete cascade,
 clan_id uuid not null references private.clans(id) on delete cascade,
 seed integer not null, joined_by uuid not null references auth.users(id), joined_at timestamptz not null default now(),
 primary key(championship_id,clan_id), unique(championship_id,seed)
);
create table if not exists private.clan_championship_bracket (
 id uuid primary key default gen_random_uuid(), championship_id uuid not null references private.clan_championships(id) on delete cascade,
 round_number integer not null check(round_number between 1 and 3), match_number integer not null,
 clan_a_id uuid not null references private.clans(id), clan_b_id uuid not null references private.clans(id),
 challenge_id uuid references private.clan_challenges(id), match_id uuid references public.matches(id),
 winner_clan_id uuid references private.clans(id),
 status text not null default 'ready' check(status in ('ready','waiting','in_progress','completed')),
 created_at timestamptz not null default now(), unique(championship_id,round_number,match_number), check(clan_a_id<>clan_b_id)
);
create table if not exists private.clan_championship_honors (
 id uuid primary key default gen_random_uuid(), championship_id uuid not null references private.clan_championships(id) on delete cascade,
 clan_id uuid not null references private.clans(id) on delete cascade,
 placement integer not null check(placement in (1,2)), awarded_at timestamptz not null default now(),
 unique(championship_id,clan_id), unique(championship_id,placement)
);
alter table private.clan_championships enable row level security;
alter table private.clan_championship_entries enable row level security;
alter table private.clan_championship_bracket enable row level security;
alter table private.clan_championship_honors enable row level security;
revoke all on private.clan_championships,private.clan_championship_entries,private.clan_championship_bracket,private.clan_championship_honors from public,anon,authenticated;
insert into private.clan_championships(championship_key,title_fa,description_fa)
values('clan_cup_2026_first','جام قهرمانی کلن‌ها','هشت کلن در سه مرحله حذفی برای کسب عنوان قهرمانی رقابت می‌کنند. هر مسابقه با ترکیب ۲ تا ۴ نفره از هر کلن برگزار می‌شود.')
on conflict(championship_key) do nothing;

CREATE OR REPLACE FUNCTION private.advance_clan_championship()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_team private.clan_team_matches%rowtype; v_br private.clan_championship_bracket%rowtype;
 v_winner uuid; v_round_count integer; v_next_round integer; v_match_no integer:=0;
 v_prev record; v_challenge uuid; v_a uuid; v_b uuid;
begin
 if old.status='completed' or new.status<>'completed' then return new; end if;
 select * into v_team from private.clan_team_matches where match_id=new.id;
 if not found then return new; end if;
 select * into v_br from private.clan_championship_bracket where match_id=new.id for update;
 if not found or v_br.status='completed' then return new; end if;
 select clan_id into v_winner from (
  select x.clan_id,sum(mp.score) as score,sum(mp.correct_answers) as correct,sum(mp.response_time_ms) as response_time
  from private.clan_team_match_players x join public.match_players mp on mp.match_id=x.match_id and mp.user_id=x.user_id
  where x.match_id=new.id group by x.clan_id
  order by sum(mp.score) desc,sum(mp.correct_answers) desc,sum(mp.response_time_ms) asc,x.clan_id limit 1
 ) s;
 update private.clan_championship_bracket set winner_clan_id=v_winner,status='completed' where id=v_br.id;
 if v_br.round_number=3 then
  update private.clan_championships set status='completed',champion_clan_id=v_winner,
   runner_up_clan_id=case when v_winner=v_br.clan_a_id then v_br.clan_b_id else v_br.clan_a_id end,completed_at=now()
  where id=v_br.championship_id;
  insert into private.clan_championship_honors(championship_id,clan_id,placement)
  values(v_br.championship_id,v_winner,1),(v_br.championship_id,case when v_winner=v_br.clan_a_id then v_br.clan_b_id else v_br.clan_a_id end,2)
  on conflict do nothing;
  perform private.award_clan_championship_prizes(v_br.championship_id);
 else
  select count(*) into v_round_count from private.clan_championship_bracket
   where championship_id=v_br.championship_id and round_number=v_br.round_number and status='completed';
  if v_round_count=(8/(2^v_br.round_number))::integer then
   v_next_round:=v_br.round_number+1;
   for v_prev in select match_number,winner_clan_id from private.clan_championship_bracket
    where championship_id=v_br.championship_id and round_number=v_br.round_number order by match_number
   loop
    if v_match_no%2=0 then v_a:=v_prev.winner_clan_id;
    else
     v_b:=v_prev.winner_clan_id;
     insert into private.clan_challenges(challenger_clan_id,opponent_clan_id,created_by,status,starts_at,ends_at)
     values(v_a,v_b,new.created_by,'active',now(),now()+interval '90 days') returning id into v_challenge;
     insert into private.clan_championship_bracket(championship_id,round_number,match_number,clan_a_id,clan_b_id,challenge_id)
     values(v_br.championship_id,v_next_round,(v_match_no+1)/2,v_a,v_b,v_challenge);
    end if;
    v_match_no:=v_match_no+1;
   end loop;
  end if;
 end if;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 select cm.user_id,'clan_championship_round_result','نتیجه جام کلن‌ها ثبت شد',
  case when v_winner=cm.clan_id then 'کلن شما به مرحله بعد صعود کرد!' else 'مسابقه این مرحله به پایان رسید.' end,
  jsonb_build_object('championship_id',v_br.championship_id,'bracket_match_id',v_br.id,'winner_clan_id',v_winner)
 from private.clan_members cm where cm.left_at is null and cm.clan_id in (v_br.clan_a_id,v_br.clan_b_id);
 return new;
end $function$
;

CREATE OR REPLACE FUNCTION private.award_clan_championship_prizes(p_championship_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_ch private.clan_championships%rowtype; v_rec record; v_coins bigint; v_gems bigint; v_placement integer; v_inserted integer;
begin
 select * into v_ch from private.clan_championships where id=p_championship_id;
 for v_rec in select cm.user_id,cm.clan_id,case when cm.clan_id=v_ch.champion_clan_id then 1 else 2 end as placement
  from private.clan_members cm where cm.left_at is null and cm.clan_id in (v_ch.champion_clan_id,v_ch.runner_up_clan_id)
 loop
  v_placement:=v_rec.placement; v_coins:=case when v_placement=1 then 500 else 200 end; v_gems:=case when v_placement=1 then 1 else 0 end;
  insert into public.wallets(user_id,coins,gems) values(v_rec.user_id,0,0) on conflict(user_id) do nothing;
  insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
  values(v_rec.user_id,'coins',v_coins,'reward','clan_championship',p_championship_id,
   'clan-cup:'||p_championship_id::text||':'||v_rec.user_id::text||':coins',jsonb_build_object('placement',v_placement,'clan_id',v_rec.clan_id))
  on conflict(idempotency_key) do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted=1 then update public.wallets set coins=coins+v_coins,updated_at=now() where user_id=v_rec.user_id; end if;
  if v_gems>0 then
   insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
   values(v_rec.user_id,'gems',v_gems,'reward','clan_championship',p_championship_id,
    'clan-cup:'||p_championship_id::text||':'||v_rec.user_id::text||':gems',jsonb_build_object('placement',v_placement,'clan_id',v_rec.clan_id))
   on conflict(idempotency_key) do nothing;
   get diagnostics v_inserted = row_count;
   if v_inserted=1 then update public.wallets set gems=gems+v_gems,updated_at=now() where user_id=v_rec.user_id; end if;
  end if;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  select v_rec.user_id,'clan_championship_prize',
   case when v_placement=1 then 'قهرمان جام کلن‌ها شدی!' else 'نایب‌قهرمان جام کلن‌ها شدی!' end,
   case when v_placement=1 then '۵۰۰ سکه و ۱ الماس به پاداش قهرمانی تو اضافه شد.' else '۲۰۰ سکه به پاداش نایب‌قهرمانی تو اضافه شد.' end,
   jsonb_build_object('championship_id',p_championship_id,'placement',v_placement)
  where v_inserted=1;
 end loop;
end $function$
;

CREATE OR REPLACE FUNCTION private.create_clan_championship_match(p_bracket_match_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_user uuid:=auth.uid(); v_row private.clan_championship_bracket%rowtype; v_result jsonb; v_match uuid;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_row from private.clan_championship_bracket where id=p_bracket_match_id for update;
 if not found or v_row.status not in ('ready','waiting') then raise exception 'Championship match is not available'; end if;
 if not exists(select 1 from private.clan_members where user_id=v_user and left_at is null and role in ('leader','officer') and clan_id in (v_row.clan_a_id,v_row.clan_b_id)) then
  raise exception 'Only a leader or officer of a participating clan can open the room' using errcode='42501';
 end if;
 if v_row.match_id is not null then return jsonb_build_object('success',true,'match_id',v_row.match_id); end if;
 v_result:=private.create_clan_team_match(v_row.challenge_id);
 v_match:=(v_result->>'match_id')::uuid;
 update private.clan_championship_bracket set match_id=v_match,status='waiting' where id=p_bracket_match_id;
 return jsonb_build_object('success',true,'match_id',v_match);
end $function$
;

CREATE OR REPLACE FUNCTION private.get_clan_championship()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_user uuid:=auth.uid(); v_ch private.clan_championships%rowtype; v_clan uuid; v_role text; v_entries jsonb; v_bracket jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select clan_id,role into v_clan,v_role from private.clan_members where user_id=v_user and left_at is null;
 select * into v_ch from private.clan_championships where status in ('registration','in_progress') order by created_at desc limit 1;
 if not found then select * into v_ch from private.clan_championships order by created_at desc limit 1; end if;
 if not found then return jsonb_build_object('championship',null,'my_role',v_role); end if;
 select coalesce(jsonb_agg(jsonb_build_object('clan_id',e.clan_id,'clan_name',c.name,'clan_tag',c.tag,'seed',e.seed,'joined_at',e.joined_at,'is_my_clan',e.clan_id=v_clan) order by e.seed),'[]'::jsonb)
 into v_entries from private.clan_championship_entries e join private.clans c on c.id=e.clan_id where e.championship_id=v_ch.id;
 select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'round_number',b.round_number,'match_number',b.match_number,
  'clan_a_id',b.clan_a_id,'clan_a_name',ca.name,'clan_a_tag',ca.tag,'clan_b_id',b.clan_b_id,'clan_b_name',cb.name,'clan_b_tag',cb.tag,
  'match_id',b.match_id,'winner_clan_id',b.winner_clan_id,'status',b.status,
  'my_match',(v_clan=b.clan_a_id or v_clan=b.clan_b_id),
  'my_joined',exists(select 1 from private.clan_team_match_players tp where tp.match_id=b.match_id and tp.user_id=v_user))
  order by b.round_number,b.match_number),'[]'::jsonb)
 into v_bracket from private.clan_championship_bracket b join private.clans ca on ca.id=b.clan_a_id join private.clans cb on cb.id=b.clan_b_id
 where b.championship_id=v_ch.id;
 return jsonb_build_object('my_role',v_role,'championship',jsonb_build_object('id',v_ch.id,'key',v_ch.championship_key,
  'title',v_ch.title_fa,'description',v_ch.description_fa,'capacity',v_ch.capacity,'status',v_ch.status,
  'champion_clan_id',v_ch.champion_clan_id,'runner_up_clan_id',v_ch.runner_up_clan_id,
  'participant_count',(select count(*) from private.clan_championship_entries where championship_id=v_ch.id),
  'joined',exists(select 1 from private.clan_championship_entries where championship_id=v_ch.id and clan_id=v_clan),'my_clan_id',v_clan),
  'entries',v_entries,'bracket',v_bracket);
end $function$
;

CREATE OR REPLACE FUNCTION private.join_clan_championship()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_user uuid:=auth.uid(); v_clan uuid; v_role text; v_ch private.clan_championships%rowtype;
 v_count integer; v_members integer; v_seed integer; v_pair integer; v_a uuid; v_b uuid; v_challenge uuid; v_draw uuid[];
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select clan_id,role into v_clan,v_role from private.clan_members where user_id=v_user and left_at is null;
 if v_clan is null then raise exception 'Join a clan first'; end if;
 if v_role not in ('leader','officer') then raise exception 'Only clan leaders or officers can register'; end if;
 perform pg_advisory_xact_lock(hashtextextended('clan-championship-registration',0));
 select * into v_ch from private.clan_championships where status='registration' order by created_at desc limit 1 for update;
 if not found then raise exception 'Registration is closed'; end if;
 if exists(select 1 from private.clan_championship_entries where championship_id=v_ch.id and clan_id=v_clan) then
  return jsonb_build_object('success',true,'already_joined',true);
 end if;
 select count(*) into v_members from private.clan_members where clan_id=v_clan and left_at is null;
 if v_members<2 then raise exception 'At least two active clan members are required'; end if;
 select count(*) into v_count from private.clan_championship_entries where championship_id=v_ch.id;
 if v_count>=v_ch.capacity then raise exception 'Championship is full'; end if;
 v_seed:=v_count+1;
 insert into private.clan_championship_entries(championship_id,clan_id,seed,joined_by) values(v_ch.id,v_clan,v_seed,v_user);
 select count(*) into v_count from private.clan_championship_entries where championship_id=v_ch.id;
 if v_count=v_ch.capacity then
  update private.clan_championships set status='in_progress',started_at=now() where id=v_ch.id;
  select array_agg(clan_id order by random()) into v_draw from private.clan_championship_entries where championship_id=v_ch.id;
  for v_pair in 1..4 loop
   v_a:=v_draw[(v_pair*2)-1]; v_b:=v_draw[v_pair*2];
   insert into private.clan_challenges(challenger_clan_id,opponent_clan_id,created_by,status,starts_at,ends_at)
   values(v_a,v_b,v_user,'active',now(),now()+interval '90 days') returning id into v_challenge;
   insert into private.clan_championship_bracket(championship_id,round_number,match_number,clan_a_id,clan_b_id,challenge_id)
   values(v_ch.id,1,v_pair,v_a,v_b,v_challenge);
  end loop;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  select cm.user_id,'clan_championship_started','جام قهرمانی کلن‌ها آغاز شد',
   'قرعه‌کشی انجام شد. مسابقه مرحله اول را از صفحه کلن‌ها آغاز کن.',jsonb_build_object('championship_id',v_ch.id)
  from private.clan_members cm join private.clan_championship_entries e on e.clan_id=cm.clan_id
  where e.championship_id=v_ch.id and cm.left_at is null;
 end if;
 return jsonb_build_object('success',true,'participant_count',v_count,'capacity',v_ch.capacity,'started',v_count=v_ch.capacity);
end $function$
;

CREATE OR REPLACE FUNCTION private.join_clan_championship_match(p_bracket_match_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_user uuid:=auth.uid(); v_row private.clan_championship_bracket%rowtype;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_row from private.clan_championship_bracket where id=p_bracket_match_id;
 if not found or v_row.match_id is null or v_row.status not in ('waiting','in_progress') then raise exception 'Championship room is not open'; end if;
 return private.join_clan_team_match(v_row.match_id);
end $function$
;

CREATE OR REPLACE FUNCTION public.create_clan_championship_match(p_bracket_match_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ select private.create_clan_championship_match(p_bracket_match_id) $function$
;

CREATE OR REPLACE FUNCTION public.get_clan_championship()
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ select private.get_clan_championship() $function$
;

CREATE OR REPLACE FUNCTION public.join_clan_championship()
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ select private.join_clan_championship() $function$
;

CREATE OR REPLACE FUNCTION public.join_clan_championship_match(p_bracket_match_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ select private.join_clan_championship_match(p_bracket_match_id) $function$
;

drop trigger if exists advance_clan_championship_after_match on public.matches;
create trigger advance_clan_championship_after_match after update of status on public.matches
for each row execute function private.advance_clan_championship();


revoke all on function private.get_clan_championship(),private.join_clan_championship(),private.create_clan_championship_match(uuid),private.join_clan_championship_match(uuid),private.advance_clan_championship(),private.award_clan_championship_prizes(uuid) from public,anon,authenticated;
revoke all on function public.get_clan_championship(),public.join_clan_championship(),public.create_clan_championship_match(uuid),public.join_clan_championship_match(uuid) from public,anon;
grant execute on function public.get_clan_championship(),public.join_clan_championship(),public.create_clan_championship_match(uuid),public.join_clan_championship_match(uuid) to authenticated;
