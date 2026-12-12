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
revoke all on function private.get_clan_championship() from public,anon,authenticated;
