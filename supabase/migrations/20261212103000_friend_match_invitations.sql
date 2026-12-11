-- Friend-to-friend duel invitations. Match state and membership are created atomically on acceptance.
create table public.match_invitations (
  id uuid primary key default gen_random_uuid(),
  inviter_user_id uuid not null references auth.users(id) on delete cascade,
  invitee_user_id uuid not null references auth.users(id) on delete cascade,
  match_id uuid references public.matches(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','accepted','declined','cancelled','expired')),
  expires_at timestamptz not null default (now() + interval '2 minutes'),
  responded_at timestamptz,
  created_at timestamptz not null default now(),
  constraint match_invitations_distinct_users check (inviter_user_id <> invitee_user_id)
);
create unique index match_invitations_one_pending_pair on public.match_invitations (inviter_user_id, invitee_user_id) where status = 'pending';
create index match_invitations_inbox_idx on public.match_invitations (invitee_user_id, created_at desc) where status = 'pending';
create index match_invitations_outbox_idx on public.match_invitations (inviter_user_id, created_at desc);
alter table public.match_invitations enable row level security;
create policy "participants can read match invitations" on public.match_invitations for select to authenticated using (auth.uid() = inviter_user_id or auth.uid() = invitee_user_id);
revoke all on public.match_invitations from anon, authenticated;
grant select on public.match_invitations to authenticated;

create or replace function private.create_match_invitation(p_friend_id uuid)
returns uuid language plpgsql security definer set search_path = ''
as $function$
declare v_me uuid := auth.uid(); v_invitation_id uuid;
begin
  if v_me is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  if p_friend_id is null or p_friend_id = v_me then raise exception 'Invalid friend' using errcode = '22023'; end if;
  if not exists (select 1 from public.friendships f where f.status = 'accepted' and f.user_low = least(v_me,p_friend_id) and f.user_high = greatest(v_me,p_friend_id)) then
    raise exception 'Invitations are only available to accepted friends' using errcode = '42501';
  end if;
  update public.match_invitations set status='expired' where status='pending' and expires_at<=now()
    and ((inviter_user_id=v_me and invitee_user_id=p_friend_id) or (inviter_user_id=p_friend_id and invitee_user_id=v_me));
  if exists (select 1 from public.match_invitations i where i.status='pending' and i.expires_at>now()
    and ((i.inviter_user_id=v_me and i.invitee_user_id=p_friend_id) or (i.inviter_user_id=p_friend_id and i.invitee_user_id=v_me))) then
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

create or replace function private.respond_match_invitation(p_invitation_id uuid,p_accept boolean)
returns uuid language plpgsql security definer set search_path = ''
as $function$
declare v_me uuid := auth.uid(); v_invitation public.match_invitations%rowtype; v_match_id uuid;
begin
  if v_me is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  select * into v_invitation from public.match_invitations where id=p_invitation_id and invitee_user_id=v_me for update;
  if not found then raise exception 'Invitation not found' using errcode = 'P0002'; end if;
  if v_invitation.status <> 'pending' then raise exception 'Invitation is no longer pending' using errcode = '55000'; end if;
  if v_invitation.expires_at<=now() then
    update public.match_invitations set status='expired',responded_at=now() where id=p_invitation_id;
    raise exception 'Invitation expired' using errcode = '57014';
  end if;
  if not exists(select 1 from public.friendships f where f.status='accepted' and f.user_low=least(v_me,v_invitation.inviter_user_id) and f.user_high=greatest(v_me,v_invitation.inviter_user_id)) then
    update public.match_invitations set status='cancelled',responded_at=now() where id=p_invitation_id;
    raise exception 'Friendship is no longer active' using errcode = '42501';
  end if;
  if p_accept then
    insert into public.matches(mode,status,created_by,question_count) values('duel','waiting',v_invitation.inviter_user_id,10) returning id into v_match_id;
    insert into public.match_players(match_id,user_id,seat) values(v_match_id,v_invitation.inviter_user_id,1),(v_match_id,v_me,2);
    update public.match_invitations set status='accepted',match_id=v_match_id,responded_at=now() where id=p_invitation_id;
    insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
    values(v_invitation.inviter_user_id,'match_invitation_accepted','دعوت پذیرفته شد','دوستت دعوت مسابقه را پذیرفت.',jsonb_build_object('invitation_id',p_invitation_id,'match_id',v_match_id));
  else
    update public.match_invitations set status='declined',responded_at=now() where id=p_invitation_id;
    insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
    values(v_invitation.inviter_user_id,'match_invitation_declined','دعوت رد شد','دوستت دعوت مسابقه را نپذیرفت.',jsonb_build_object('invitation_id',p_invitation_id));
  end if;
  return v_match_id;
end;
$function$;

create or replace function private.cancel_match_invitation(p_invitation_id uuid)
returns boolean language plpgsql security definer set search_path = ''
as $function$
declare v_me uuid := auth.uid(); v_count integer;
begin
  if v_me is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  update public.match_invitations set status='cancelled',responded_at=now()
    where id=p_invitation_id and inviter_user_id=v_me and status='pending';
  get diagnostics v_count=row_count; return v_count=1;
end;
$function$;

create or replace function public.create_match_invitation(p_friend_id uuid)
returns uuid language sql set search_path='' as $function$ select private.create_match_invitation(p_friend_id); $function$;
create or replace function public.respond_match_invitation(p_invitation_id uuid,p_accept boolean)
returns uuid language sql set search_path='' as $function$ select private.respond_match_invitation(p_invitation_id,p_accept); $function$;
create or replace function public.cancel_match_invitation(p_invitation_id uuid)
returns boolean language sql set search_path='' as $function$ select private.cancel_match_invitation(p_invitation_id); $function$;

revoke all on function private.create_match_invitation(uuid) from public,anon,authenticated;
revoke all on function private.respond_match_invitation(uuid,boolean) from public,anon,authenticated;
revoke all on function private.cancel_match_invitation(uuid) from public,anon,authenticated;
grant execute on function private.create_match_invitation(uuid) to authenticated;
grant execute on function private.respond_match_invitation(uuid,boolean) to authenticated;
grant execute on function private.cancel_match_invitation(uuid) to authenticated;
revoke all on function public.create_match_invitation(uuid) from public,anon;
revoke all on function public.respond_match_invitation(uuid,boolean) from public,anon;
revoke all on function public.cancel_match_invitation(uuid) from public,anon;
grant execute on function public.create_match_invitation(uuid) to authenticated;
grant execute on function public.respond_match_invitation(uuid,boolean) to authenticated;
grant execute on function public.cancel_match_invitation(uuid) to authenticated;

do $$
begin
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='match_invitations') then
  alter publication supabase_realtime add table public.match_invitations;
 end if;
end $$;
