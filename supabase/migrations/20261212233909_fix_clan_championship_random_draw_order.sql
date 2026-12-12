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
revoke all on function private.join_clan_championship() from public,anon,authenticated;
