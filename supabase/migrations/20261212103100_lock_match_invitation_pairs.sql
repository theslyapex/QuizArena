drop index if exists public.match_invitations_one_pending_pair;
create unique index match_invitations_one_pending_pair
on public.match_invitations (
  least(inviter_user_id, invitee_user_id),
  greatest(inviter_user_id, invitee_user_id)
)
where status = 'pending';

create or replace function private.create_match_invitation(p_friend_id uuid)
returns uuid language plpgsql security definer set search_path = ''
as $function$
declare v_me uuid := auth.uid(); v_invitation_id uuid; v_pair_key text;
begin
  if v_me is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  if p_friend_id is null or p_friend_id = v_me then raise exception 'Invalid friend' using errcode = '22023'; end if;
  if not exists(select 1 from public.friendships f where f.status='accepted' and f.user_low=least(v_me,p_friend_id) and f.user_high=greatest(v_me,p_friend_id)) then
    raise exception 'Invitations are only available to accepted friends' using errcode = '42501';
  end if;
  v_pair_key := least(v_me::text,p_friend_id::text) || ':' || greatest(v_me::text,p_friend_id::text);
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_pair_key,0));
  update public.match_invitations set status='expired'
    where status='pending' and expires_at<=now()
      and least(inviter_user_id,invitee_user_id)=least(v_me,p_friend_id)
      and greatest(inviter_user_id,invitee_user_id)=greatest(v_me,p_friend_id);
  if exists(select 1 from public.match_invitations i where i.status='pending' and i.expires_at>now()
    and least(i.inviter_user_id,i.invitee_user_id)=least(v_me,p_friend_id)
    and greatest(i.inviter_user_id,i.invitee_user_id)=greatest(v_me,p_friend_id)) then
    raise exception 'A pending invitation already exists between these players' using errcode = '23505';
  end if;
  insert into public.match_invitations(inviter_user_id,invitee_user_id) values(v_me,p_friend_id) returning id into v_invitation_id;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  select p_friend_id,'match_invitation','دعوت به مسابقه',coalesce(p.display_name,'یکی از دوستانت') || ' تو را به یک دوئل دعوت کرده است.',
    jsonb_build_object('invitation_id',v_invitation_id,'from_user_id',v_me)
  from public.profiles p where p.user_id=v_me;
  return v_invitation_id;
end;
$function$;
