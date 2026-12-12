create unique index if not exists clan_challenges_one_open_pair
on private.clan_challenges(least(challenger_clan_id,opponent_clan_id),greatest(challenger_clan_id,opponent_clan_id))
where status in ('pending','active');
create or replace function private.request_clan_join(p_clan_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid();v_clan private.clans%rowtype;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000';end if;
 perform pg_advisory_xact_lock(hashtextextended(v_user::text,0));
 if exists(select 1 from private.clan_members where user_id=v_user and left_at is null) then raise exception 'Leave your current clan first';end if;
 select * into v_clan from private.clans where id=p_clan_id and archived_at is null;
 if not found then raise exception 'Clan not found';end if;
 if not v_clan.is_open then raise exception 'This clan is invite-only';end if;
 if (select count(*) from private.clan_members where clan_id=p_clan_id and left_at is null)>=v_clan.member_limit then raise exception 'Clan is full';end if;
 insert into private.clan_join_requests(clan_id,user_id,status) values(p_clan_id,v_user,'pending')
 on conflict(clan_id,user_id) do update set status='pending',created_at=now(),reviewed_at=null,reviewed_by=null;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 select m.user_id,'clan_join_request','درخواست عضویت جدید','یک بازیکن برای پیوستن به کلن «'||v_clan.name||'» درخواست داده است.',jsonb_build_object('clan_id',v_clan.id)
 from private.clan_members m where m.clan_id=v_clan.id and m.left_at is null and m.role in ('leader','officer');
 return jsonb_build_object('success',true,'requested',true);
end $$;
create or replace function private.create_clan_challenge(p_opponent_clan_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid();v_my_clan uuid;v_id uuid;v_name text;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000';end if;
 select clan_id into v_my_clan from private.clan_members where user_id=v_user and left_at is null and role in ('leader','officer');
 if v_my_clan is null then raise exception 'Only clan leaders and officers can challenge';end if;
 if v_my_clan=p_opponent_clan_id then raise exception 'Cannot challenge your own clan';end if;
 if not exists(select 1 from private.clans where id=p_opponent_clan_id and archived_at is null) then raise exception 'Opponent clan not found';end if;
 update private.clan_challenges set status='finished' where status='active' and ends_at<=now();
 if exists(select 1 from private.clan_challenges where status in ('pending','active') and ((challenger_clan_id=v_my_clan and opponent_clan_id=p_opponent_clan_id) or (challenger_clan_id=p_opponent_clan_id and opponent_clan_id=v_my_clan))) then raise exception 'An active challenge already exists';end if;
 insert into private.clan_challenges(challenger_clan_id,opponent_clan_id,created_by) values(v_my_clan,p_opponent_clan_id,v_user) returning id into v_id;
 select name into v_name from private.clans where id=v_my_clan;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 select m.user_id,'clan_challenge_received','دعوت به رقابت کلنی','کلن «'||v_name||'» شما را به رقابت دعوت کرده است.',jsonb_build_object('challenge_id',v_id)
 from private.clan_members m where m.clan_id=p_opponent_clan_id and m.left_at is null and m.role in ('leader','officer');
 return jsonb_build_object('success',true,'challenge_id',v_id);
end $$;
create or replace function private.respond_clan_challenge(p_challenge_id uuid,p_accept boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid();v_c private.clan_challenges%rowtype;v_my_clan uuid;v_name text;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000';end if;
 select clan_id into v_my_clan from private.clan_members where user_id=v_user and left_at is null and role in ('leader','officer');
 select * into v_c from private.clan_challenges where id=p_challenge_id for update;
 if not found or v_c.status<>'pending' or v_c.opponent_clan_id<>v_my_clan then raise exception 'Challenge unavailable' using errcode='42501';end if;
 if p_accept then
  update private.clan_challenges set status='active',starts_at=now(),ends_at=now()+interval '7 days' where id=p_challenge_id;
  select name into v_name from private.clans where id=v_my_clan;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  select m.user_id,'clan_challenge_accepted','رقابت کلنی پذیرفته شد','کلن «'||v_name||'» دعوت شما را پذیرفت. رقابت ۷ روزه آغاز شد.',jsonb_build_object('challenge_id',p_challenge_id)
  from private.clan_members m where m.clan_id=v_c.challenger_clan_id and m.left_at is null and m.role in ('leader','officer');
 else update private.clan_challenges set status='declined' where id=p_challenge_id;end if;
 return jsonb_build_object('success',true,'accepted',p_accept);
end $$;
create or replace function private.leave_clan()
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid();v_member private.clan_members%rowtype;v_count integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000';end if;
 perform pg_advisory_xact_lock(hashtextextended(v_user::text,0));
 select * into v_member from private.clan_members where user_id=v_user and left_at is null for update;
 if not found then raise exception 'You are not in a clan';end if;
 select count(*) into v_count from private.clan_members where clan_id=v_member.clan_id and left_at is null;
 if v_member.role='leader' and v_count>1 then raise exception 'Transfer leadership before leaving';end if;
 update private.clan_members set left_at=now() where clan_id=v_member.clan_id and user_id=v_user and left_at is null;
 if v_member.role='leader' then update private.clans set archived_at=now(),updated_at=now() where id=v_member.clan_id;end if;
 update private.clan_join_requests set status='cancelled' where user_id=v_user and status='pending';
 return jsonb_build_object('success',true);
end $$;