create table if not exists private.clan_invitations(
 id uuid primary key default gen_random_uuid(),clan_id uuid not null references private.clans(id) on delete cascade,
 invited_user_id uuid not null references auth.users(id) on delete cascade,invited_by uuid not null references auth.users(id),
 status text not null default 'pending' check(status in ('pending','accepted','rejected','cancelled')),
 created_at timestamptz not null default now(),responded_at timestamptz,unique(clan_id,invited_user_id)
);
alter table private.clan_invitations enable row level security;
revoke all on private.clan_invitations from public,anon,authenticated;

create or replace function private.invite_clan_player(p_username text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid();v_clan uuid;v_target uuid;v_name text;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000';end if;
 select clan_id into v_clan from private.clan_members where user_id=v_user and left_at is null and role in ('leader','officer');
 if v_clan is null then raise exception 'Only clan leaders and officers can invite';end if;
 select user_id,display_name into v_target,v_name from public.profiles where lower(username)=lower(btrim(p_username)) limit 1;
 if v_target is null then raise exception 'Player not found';end if;
 if v_target=v_user then raise exception 'Cannot invite yourself';end if;
 if exists(select 1 from private.clan_members where user_id=v_target and left_at is null) then raise exception 'Player already belongs to a clan';end if;
 if (select count(*) from private.clan_members where clan_id=v_clan and left_at is null)>=(select member_limit from private.clans where id=v_clan) then raise exception 'Clan is full';end if;
 insert into private.clan_invitations(clan_id,invited_user_id,invited_by,status) values(v_clan,v_target,v_user,'pending')
 on conflict(clan_id,invited_user_id) do update set invited_by=v_user,status='pending',created_at=now(),responded_at=null;
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 select v_target,'clan_invitation','دعوت به عضویت در کلن','برای پیوستن به کلن «'||c.name||'» دعوت شده‌ای.',jsonb_build_object('clan_id',c.id) from private.clans c where c.id=v_clan;
 return jsonb_build_object('success',true,'invited_user_id',v_target,'display_name',v_name);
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
  insert into private.clan_members(clan_id,user_id,role) values(v_inv.clan_id,v_user,'member');
  update private.clan_invitations set status='accepted',responded_at=now() where id=p_invitation_id;
  insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
  select m.user_id,'clan_invitation_accepted','دعوت کلن پذیرفته شد','بازیکن جدید به کلن «'||v_clan.name||'» پیوست.',jsonb_build_object('clan_id',v_clan.id)
  from private.clan_members m where m.clan_id=v_inv.clan_id and m.left_at is null and m.role in ('leader','officer');
 else update private.clan_invitations set status='rejected',responded_at=now() where id=p_invitation_id;end if;
 return jsonb_build_object('success',true,'accepted',p_accept);
end $$;

create or replace function private.get_clan_hub()
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid();v_clan_id uuid;v_clan jsonb;v_members jsonb;v_requests jsonb;v_challenges jsonb;v_leaderboard jsonb;v_invitations jsonb;v_week date;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000';end if;
 v_week:=date_trunc('week',now() at time zone 'Asia/Tehran')::date;
 select clan_id into v_clan_id from private.clan_members where user_id=v_user and left_at is null limit 1;
 if v_clan_id is not null then
  select jsonb_build_object('id',c.id,'name',c.name,'tag',c.tag,'description',c.description,'is_open',c.is_open,'member_limit',c.member_limit,'created_at',c.created_at,'role',m.role,'owner_user_id',c.owner_user_id,'week_points',coalesce(s.points,0),'week_wins',coalesce(s.wins,0),'week_matches',coalesce(s.matches,0))
  into v_clan from private.clans c join private.clan_members m on m.clan_id=c.id and m.user_id=v_user and m.left_at is null left join private.clan_weekly_stats s on s.clan_id=c.id and s.week_start=v_week where c.id=v_clan_id;
  select coalesce(jsonb_agg(jsonb_build_object('user_id',m.user_id,'role',m.role,'joined_at',m.joined_at,'username',p.username,'display_name',p.display_name,'level',p.level,'xp',p.xp) order by case m.role when 'leader' then 0 when 'officer' then 1 else 2 end,m.joined_at),'[]'::jsonb)
  into v_members from private.clan_members m join public.profiles p on p.user_id=m.user_id where m.clan_id=v_clan_id and m.left_at is null;
  if exists(select 1 from private.clan_members where clan_id=v_clan_id and user_id=v_user and left_at is null and role in ('leader','officer')) then
   select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'user_id',r.user_id,'username',p.username,'display_name',p.display_name,'created_at',r.created_at) order by r.created_at),'[]'::jsonb)
   into v_requests from private.clan_join_requests r join public.profiles p on p.user_id=r.user_id where r.clan_id=v_clan_id and r.status='pending';
  else v_requests:='[]'::jsonb;end if;
 else v_clan:=null;v_members:='[]'::jsonb;v_requests:='[]'::jsonb;end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'clan_id',i.clan_id,'clan_name',c.name,'clan_tag',c.tag,'invited_by',i.invited_by,'created_at',i.created_at) order by i.created_at desc),'[]'::jsonb)
 into v_invitations from private.clan_invitations i join private.clans c on c.id=i.clan_id where i.invited_user_id=v_user and i.status='pending' and c.archived_at is null;
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'challenger_clan_id',c.challenger_clan_id,'opponent_clan_id',c.opponent_clan_id,'challenger_name',a.name,'challenger_tag',a.tag,'opponent_name',b.name,'opponent_tag',b.tag,'status',case when c.status='active' and c.ends_at<=now() then 'finished' else c.status end,'starts_at',c.starts_at,'ends_at',c.ends_at,'my_score',coalesce((select sum(x.points) from private.clan_match_contributions x where x.challenge_id=c.id and x.clan_id=v_clan_id),0),'opponent_score',coalesce((select sum(x.points) from private.clan_match_contributions x where x.challenge_id=c.id and x.clan_id<>v_clan_id),0)) order by c.created_at desc),'[]'::jsonb)
 into v_challenges from private.clan_challenges c join private.clans a on a.id=c.challenger_clan_id join private.clans b on b.id=c.opponent_clan_id where v_clan_id is not null and (c.challenger_clan_id=v_clan_id or c.opponent_clan_id=v_clan_id);
 select coalesce(jsonb_agg(jsonb_build_object('clan_id',c.id,'name',c.name,'tag',c.tag,'points',coalesce(s.points,0),'wins',coalesce(s.wins,0),'matches',coalesce(s.matches,0),'members',(select count(*) from private.clan_members m where m.clan_id=c.id and m.left_at is null),'rank',c.row_number) order by coalesce(s.points,0) desc,coalesce(s.wins,0) desc,c.created_at),'[]'::jsonb)
 into v_leaderboard from (select c.*,row_number() over(order by coalesce(s.points,0) desc,coalesce(s.wins,0) desc,c.created_at) as row_number from private.clans c left join private.clan_weekly_stats s on s.clan_id=c.id and s.week_start=v_week where c.archived_at is null) c left join private.clan_weekly_stats s on s.clan_id=c.id and s.week_start=v_week;
 return jsonb_build_object('my_clan',v_clan,'members',v_members,'join_requests',v_requests,'challenges',v_challenges,'leaderboard',v_leaderboard,'invitations',v_invitations,'week_start',v_week);
end $$;
create or replace function public.invite_clan_player(p_username text) returns jsonb language sql security definer set search_path='' as $$ select private.invite_clan_player(p_username) $$;
create or replace function public.respond_clan_invitation(p_invitation_id uuid,p_accept boolean) returns jsonb language sql security definer set search_path='' as $$ select private.respond_clan_invitation(p_invitation_id,p_accept) $$;
revoke all on function public.invite_clan_player(text),public.respond_clan_invitation(uuid,boolean) from public,anon;
grant execute on function public.invite_clan_player(text),public.respond_clan_invitation(uuid,boolean) to authenticated;
revoke all on function private.invite_clan_player(text),private.respond_clan_invitation(uuid,boolean) from public,anon,authenticated;
