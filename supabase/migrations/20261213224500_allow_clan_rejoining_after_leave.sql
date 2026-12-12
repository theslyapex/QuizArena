-- Reactivate a previous membership row when a former player rejoins the same clan.
create or replace function private.review_clan_join_request(p_request_id uuid,p_approve boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid();v_req private.clan_join_requests%rowtype;v_clan private.clans%rowtype;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000';end if;
 select r.* into v_req from private.clan_join_requests r where r.id=p_request_id for update;
 if not found then raise exception 'Request not found';end if;
 if not exists(select 1 from private.clan_members where clan_id=v_req.clan_id and user_id=v_user and left_at is null and role in ('leader','officer')) then raise exception 'Not allowed' using errcode='42501';end if;
 if v_req.status<>'pending' then raise exception 'Request already reviewed';end if;
 select * into v_clan from private.clans where id=v_req.clan_id for update;
 if p_approve then
  perform pg_advisory_xact_lock(hashtextextended(v_req.user_id::text,0));
  if exists(select 1 from private.clan_members where user_id=v_req.user_id and left_at is null) then raise exception 'Player already belongs to another clan';end if;
  if (select count(*) from private.clan_members where clan_id=v_req.clan_id and left_at is null)>=v_clan.member_limit then raise exception 'Clan is full';end if;
  insert into private.clan_members(clan_id,user_id,role) values(v_req.clan_id,v_req.user_id,'member') on conflict(clan_id,user_id) do update set role='member',joined_at=now(),left_at=null;
  update private.clan_join_requests set status='approved',reviewed_at=now(),reviewed_by=v_user where id=p_request_id;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload) values(v_req.user_id,'clan_join_approved','درخواست عضویت پذیرفته شد','به کلن «'||v_clan.name||'» پیوستی.',jsonb_build_object('clan_id',v_clan.id));
 else update private.clan_join_requests set status='rejected',reviewed_at=now(),reviewed_by=v_user where id=p_request_id;end if;
 return jsonb_build_object('success',true,'approved',p_approve);
end $$;
create or replace function private.respond_clan_invitation(p_invitation_id uuid,p_accept boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid();v_inv private.clan_invitations%rowtype;v_clan private.clans%rowtype;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000';end if;
 select * into v_inv from private.clan_invitations where id=p_invitation_id and invited_user_id=v_user for update;
 if not found or v_inv.status<>'pending' then raise exception 'Invitation unavailable';end if;
 if p_accept then
  perform pg_advisory_xact_lock(hashtextextended(v_user::text,0));
  if exists(select 1 from private.clan_members where user_id=v_user and left_at is null) then raise exception 'Leave your current clan first';end if;
  select * into v_clan from private.clans where id=v_inv.clan_id for update;
  if v_clan.archived_at is not null or (select count(*) from private.clan_members where clan_id=v_inv.clan_id and left_at is null)>=v_clan.member_limit then raise exception 'Clan is unavailable or full';end if;
  insert into private.clan_members(clan_id,user_id,role) values(v_inv.clan_id,v_user,'member') on conflict(clan_id,user_id) do update set role='member',joined_at=now(),left_at=null;
  update private.clan_invitations set status='accepted',responded_at=now() where id=p_invitation_id;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  select m.user_id,'clan_invitation_accepted','دعوت کلن پذیرفته شد','بازیکن جدید به کلن «'||v_clan.name||'» پیوست.',jsonb_build_object('clan_id',v_clan.id) from private.clan_members m where m.clan_id=v_inv.clan_id and m.left_at is null and m.role in ('leader','officer');
 else update private.clan_invitations set status='rejected',responded_at=now() where id=p_invitation_id;end if;
 return jsonb_build_object('success',true,'accepted',p_accept);
end $$;