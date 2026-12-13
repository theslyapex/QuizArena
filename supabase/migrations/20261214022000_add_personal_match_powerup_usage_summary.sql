create or replace function private.get_my_match_powerup_summary(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $fn$
declare v_user uuid:=auth.uid(); v_summary jsonb; v_total integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_user) then
  raise exception 'You are not a participant' using errcode='42501';
 end if;
 select count(*)::integer into v_total from private.match_powerup_uses
 where match_id=p_match_id and user_id=v_user;
 select coalesce(jsonb_agg(jsonb_build_object(
   'item_key',grouped.item_key,'usage_count',grouped.usage_count,
   'question_positions',grouped.question_positions
 ) order by grouped.item_key),'[]'::jsonb) into v_summary
 from (
  select u.item_key,count(*)::integer usage_count,
   coalesce(jsonb_agg(mq.position order by mq.position),'[]'::jsonb) question_positions
  from private.match_powerup_uses u
  left join public.match_questions mq on mq.match_id=u.match_id and mq.question_id=u.question_id
  where u.match_id=p_match_id and u.user_id=v_user group by u.item_key
 ) grouped;
 return jsonb_build_object('total_uses',v_total,'items',v_summary);
end;
$fn$;
create or replace function public.get_my_match_powerup_summary(p_match_id uuid)
returns jsonb language sql security definer set search_path=''
as $fn$ select private.get_my_match_powerup_summary(p_match_id); $fn$;
revoke all on function private.get_my_match_powerup_summary(uuid) from public,anon,authenticated;
revoke all on function public.get_my_match_powerup_summary(uuid) from public,anon;
grant execute on function public.get_my_match_powerup_summary(uuid) to authenticated;