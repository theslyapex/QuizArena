create or replace function private.create_tournament_duel(p_tournament_id uuid,p_round integer,p_match integer)
returns uuid language plpgsql security definer set search_path=''
as $fn$
declare v_row private.tournament_bracket_matches%rowtype; v_match_id uuid; v_code text;
begin
 select * into v_row from private.tournament_bracket_matches where tournament_id=p_tournament_id and round_number=p_round and match_number=p_match for update;
 if not found or v_row.player_one_id is null or v_row.player_two_id is null or v_row.match_id is not null then return v_row.match_id; end if;
 v_code:='T'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
 insert into public.matches(mode,status,created_by,question_count,per_question_seconds,room_code,max_players,is_ranked)
 values('duel','waiting',v_row.player_one_id,10,15,v_code,2,false) returning id into v_match_id;
 insert into public.match_players(match_id,user_id,seat) values(v_match_id,v_row.player_one_id,1),(v_match_id,v_row.player_two_id,2);
 update private.tournament_bracket_matches set match_id=v_match_id,status='waiting' where id=v_row.id;
 return v_match_id;
end;
$fn$;
create or replace function private.join_tournament(p_tournament_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $fn$
declare v_user uuid:=auth.uid(); v_t private.tournaments%rowtype; v_count integer; v_rounds integer; v_i integer; v_pair record;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_tournament_id::text,0));
 select * into v_t from private.tournaments where id=p_tournament_id for update;
 if not found or v_t.status<>'registration' or now()>=v_t.registration_ends_at then raise exception 'Registration is closed' using errcode='55000'; end if;
 if exists(select 1 from private.tournament_entries where tournament_id=p_tournament_id and user_id=v_user) then return jsonb_build_object('success',true,'already_joined',true); end if;
 select count(*) into v_count from private.tournament_entries where tournament_id=p_tournament_id;
 if v_count>=v_t.capacity then raise exception 'Tournament is full' using errcode='23514'; end if;
 insert into private.tournament_entries(tournament_id,user_id) values(p_tournament_id,v_user);
 select count(*) into v_count from private.tournament_entries where tournament_id=p_tournament_id;
 if v_count=v_t.capacity then
  update private.tournaments set status='in_progress' where id=p_tournament_id;
  v_rounds:=case v_t.capacity when 8 then 3 when 16 then 4 else 5 end;
  for v_i in 1..(v_t.capacity/2) loop insert into private.tournament_bracket_matches(tournament_id,round_number,match_number) values(p_tournament_id,1,v_i); end loop;
  for v_i in 1..(v_t.capacity/4) loop insert into private.tournament_bracket_matches(tournament_id,round_number,match_number) values(p_tournament_id,2,v_i); end loop;
  for v_i in 1..(v_t.capacity/8) loop insert into private.tournament_bracket_matches(tournament_id,round_number,match_number) values(p_tournament_id,3,v_i); end loop;
  if v_rounds>=4 then for v_i in 1..(v_t.capacity/16) loop insert into private.tournament_bracket_matches(tournament_id,round_number,match_number) values(p_tournament_id,4,v_i); end loop; end if;
  if v_rounds=5 then insert into private.tournament_bracket_matches(tournament_id,round_number,match_number) values(p_tournament_id,5,1); end if;
  for v_pair in select row_number() over(order by random())::integer as seed,user_id from private.tournament_entries where tournament_id=p_tournament_id loop
   update private.tournament_entries set seed=v_pair.seed where tournament_id=p_tournament_id and user_id=v_pair.user_id;
  end loop;
  for v_i in 1..(v_t.capacity/2) loop
   update private.tournament_bracket_matches b set
    player_one_id=(select user_id from private.tournament_entries where tournament_id=p_tournament_id and seed=(v_i*2)-1),
    player_two_id=(select user_id from private.tournament_entries where tournament_id=p_tournament_id and seed=v_i*2)
   where b.tournament_id=p_tournament_id and b.round_number=1 and b.match_number=v_i;
   perform private.create_tournament_duel(p_tournament_id,1,v_i);
  end loop;
 end if;
 return jsonb_build_object('success',true,'joined',true,'participant_count',v_count,'capacity',v_t.capacity,'bracket_started',v_count=v_t.capacity);
end;
$fn$;
create or replace function private.get_tournaments()
returns jsonb language plpgsql security definer set search_path=''
as $fn$
declare v_user uuid:=auth.uid(); v_result jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
 'id',t.id,'title_fa',t.title_fa,'description_fa',t.description_fa,'capacity',t.capacity,'status',t.status,
 'registration_ends_at',t.registration_ends_at,'prize_coins',t.prize_coins,'prize_gems',t.prize_gems,'finalist_coins',t.finalist_coins,
 'champion_user_id',t.champion_user_id,'runner_up_user_id',t.runner_up_user_id,
 'joined',exists(select 1 from private.tournament_entries e where e.tournament_id=t.id and e.user_id=v_user),
 'participant_count',(select count(*) from private.tournament_entries e where e.tournament_id=t.id),
 'participants',coalesce((select jsonb_agg(jsonb_build_object('user_id',e.user_id,'display_name',p.display_name,'username',p.username,'seed',e.seed)
 order by e.seed nulls last,e.joined_at) from private.tournament_entries e join public.profiles p on p.user_id=e.user_id where e.tournament_id=t.id),'[]'::jsonb),
 'bracket',coalesce((select jsonb_agg(jsonb_build_object('round',b.round_number,'match_number',b.match_number,'player_one_id',b.player_one_id,'player_two_id',b.player_two_id,
 'winner_user_id',b.winner_user_id,'match_id',b.match_id,'status',b.status,'player_one_name',p1.display_name,'player_two_name',p2.display_name)
 order by b.round_number,b.match_number) from private.tournament_bracket_matches b left join public.profiles p1 on p1.user_id=b.player_one_id
 left join public.profiles p2 on p2.user_id=b.player_two_id where b.tournament_id=t.id),'[]'::jsonb)
 ) order by case t.status when 'registration' then 1 when 'in_progress' then 2 else 3 end,t.created_at desc),'[]'::jsonb)
 into v_result from private.tournaments t where t.status<>'cancelled';
 return v_result;
end;
$fn$;
revoke all on function private.create_tournament_duel(uuid,integer,integer) from public,anon,authenticated;
revoke all on function private.join_tournament(uuid) from public,anon,authenticated;
revoke all on function private.get_tournaments() from public,anon,authenticated;
create or replace function public.get_tournaments() returns jsonb language sql security definer set search_path='' as $fn$ select private.get_tournaments(); $fn$;
create or replace function public.join_tournament(p_tournament_id uuid) returns jsonb language sql security definer set search_path='' as $fn$ select private.join_tournament(p_tournament_id); $fn$;
revoke all on function public.get_tournaments() from public,anon;
revoke all on function public.join_tournament(uuid) from public,anon;
grant execute on function public.get_tournaments() to authenticated;
grant execute on function public.join_tournament(uuid) to authenticated;
