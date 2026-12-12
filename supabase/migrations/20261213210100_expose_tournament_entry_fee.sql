create or replace function private.get_tournaments()
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare v_user uuid:=auth.uid(); v_result jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
  'id',t.id,'title_fa',t.title_fa,'description_fa',t.description_fa,'capacity',t.capacity,'status',t.status,
  'registration_ends_at',t.registration_ends_at,'entry_fee_coins',t.entry_fee_coins,'prize_coins',t.prize_coins,'prize_gems',t.prize_gems,
  'finalist_coins',t.finalist_coins,'champion_user_id',t.champion_user_id,'runner_up_user_id',t.runner_up_user_id,
  'joined',exists(select 1 from private.tournament_entries e where e.tournament_id=t.id and e.user_id=v_user),
  'participant_count',(select count(*) from private.tournament_entries e where e.tournament_id=t.id),
  'participants',coalesce((select jsonb_agg(jsonb_build_object('user_id',e.user_id,'display_name',p.display_name,'username',p.username,'seed',e.seed) order by e.seed nulls last,e.joined_at) from private.tournament_entries e join public.profiles p on p.user_id=e.user_id where e.tournament_id=t.id),'[]'::jsonb),
  'bracket',coalesce((select jsonb_agg(jsonb_build_object('round',b.round_number,'match_number',b.match_number,'player_one_id',b.player_one_id,'player_two_id',b.player_two_id,'winner_user_id',b.winner_user_id,'match_id',b.match_id,'status',b.status,'player_one_name',p1.display_name,'player_two_name',p2.display_name) order by b.round_number,b.match_number) from private.tournament_bracket_matches b left join public.profiles p1 on p1.user_id=b.player_one_id left join public.profiles p2 on p2.user_id=b.player_two_id where b.tournament_id=t.id),'[]'::jsonb)
 ) order by case t.status when 'registration' then 1 when 'in_progress' then 2 else 3 end,t.created_at desc),'[]'::jsonb) into v_result from private.tournaments t where t.status<>'cancelled';
 return v_result;
end;
$function$;