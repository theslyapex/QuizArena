
create or replace function public.get_my_duel_social_messages(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $function$
declare v_me uuid:=auth.uid(); v_match public.matches%rowtype; v_messages jsonb;
begin
 if v_me is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_match from public.matches where id=p_match_id;
 if not found or v_match.mode<>'duel' then raise exception 'Invalid duel' using errcode='22023'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_me) then
  raise exception 'Only duel participants can read messages' using errcode='42501';
 end if;
 with marked as (
  update public.duel_social_messages m set seen_at=now()
  where m.match_id=p_match_id and m.recipient_user_id=v_me and m.seen_at is null
  returning m.id,m.sender_user_id,m.message,m.created_at
 )
 select coalesce(jsonb_agg(jsonb_build_object(
  'id',m.id,'sender_user_id',m.sender_user_id,'sender_name',coalesce(p.display_name,p.username,'حریف'),
  'message',m.message,'created_at',m.created_at
 ) order by m.created_at),'[]'::jsonb)
 into v_messages from marked m join public.profiles p on p.user_id=m.sender_user_id;
 return v_messages;
end;
$function$;
