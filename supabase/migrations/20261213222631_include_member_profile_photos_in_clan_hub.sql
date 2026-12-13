create or replace function private.get_clan_hub()
returns jsonb
language plpgsql
security definer
set search_path=''
as $function$
declare
 v_user uuid:=auth.uid();
 v_clan_id uuid;
 v_clan jsonb;
 v_members jsonb;
 v_requests jsonb;
 v_challenges jsonb;
 v_leaderboard jsonb;
 v_invitations jsonb;
 v_week date;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 v_week:=date_trunc('week',now() at time zone 'Asia/Tehran')::date;
 select clan_id into v_clan_id from private.clan_members where user_id=v_user and left_at is null limit 1;
 if v_clan_id is not null then
  select jsonb_build_object('id',c.id,'name',c.name,'tag',c.tag,'description',c.description,'is_open',c.is_open,'member_limit',c.member_limit,'created_at',c.created_at,'role',m.role,'owner_user_id',c.owner_user_id,'week_points',coalesce(s.points,0),'week_wins',coalesce(s.wins,0),'week_matches',coalesce(s.matches,0))
  into v_clan from private.clans c join private.clan_members m on m.clan_id=c.id and m.user_id=v_user and m.left_at is null
  left join private.clan_weekly_stats s on s.clan_id=c.id and s.week_start=v_week where c.id=v_clan_id;
  select coalesce(jsonb_agg(jsonb_build_object('user_id',m.user_id,'role',m.role,'joined_at',m.joined_at,'username',p.username,'display_name',p.display_name,'avatar_path',p.avatar_path,'level',p.level,'xp',p.xp) order by case m.role when 'leader' then 0 when 'officer' then 1 else 2 end,m.joined_at),'[]'::jsonb)
  into v_members from private.clan_members m join public.profiles p on p.user_id=m.user_id where m.clan_id=v_clan_id and m.left_at is null;
  if exists(select 1 from private.clan_members where clan_id=v_clan_id and user_id=v_user and left_at is null and role in ('leader','officer')) then
   select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'user_id',r.user_id,'username',p.username,'display_name',p.display_name,'created_at',r.created_at) order by r.created_at),'[]'::jsonb)
   into v_requests from private.clan_join_requests r join public.profiles p on p.user_id=r.user_id where r.clan_id=v_clan_id and r.status='pending';
  else v_requests:='[]'::jsonb; end if;
 else v_clan:=null; v_members:='[]'::jsonb; v_requests:='[]'::jsonb; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'clan_id',i.clan_id,'clan_name',c.name,'clan_tag',c.tag,'invited_by',i.invited_by,'created_at',i.created_at) order by i.created_at desc),'[]'::jsonb)
 into v_invitations from private.clan_invitations i join private.clans c on c.id=i.clan_id where i.invited_user_id=v_user and i.status='pending' and c.archived_at is null;
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'challenger_clan_id',c.challenger_clan_id,'opponent_clan_id',c.opponent_clan_id,'challenger_name',a.name,'challenger_tag',a.tag,'opponent_name',b.name,'opponent_tag',b.tag,'status',case when c.status='active' and c.ends_at<=now() then 'finished' else c.status end,'starts_at',c.starts_at,'ends_at',c.ends_at,'my_score',coalesce((select sum(x.points) from private.clan_match_contributions x where x.challenge_id=c.id and x.clan_id=v_clan_id),0),'opponent_score',coalesce((select sum(x.points) from private.clan_match_contributions x where x.challenge_id=c.id and x.clan_id<>v_clan_id),0)) order by c.created_at desc),'[]'::jsonb)
 into v_challenges from private.clan_challenges c join private.clans a on a.id=c.challenger_clan_id join private.clans b on b.id=c.opponent_clan_id where v_clan_id is not null and (c.challenger_clan_id=v_clan_id or c.opponent_clan_id=v_clan_id);
 select coalesce(jsonb_agg(jsonb_build_object('clan_id',c.id,'name',c.name,'tag',c.tag,'points',coalesce(s.points,0),'wins',coalesce(s.wins,0),'matches',coalesce(s.matches,0),'members',(select count(*) from private.clan_members m where m.clan_id=c.id and m.left_at is null),'rank',c.row_number) order by coalesce(s.points,0) desc,coalesce(s.wins,0) desc,c.created_at),'[]'::jsonb)
 into v_leaderboard from (select c.*,row_number() over(order by coalesce(s.points,0) desc,coalesce(s.wins,0) desc,c.created_at) as row_number from private.clans c left join private.clan_weekly_stats s on s.clan_id=c.id and s.week_start=v_week where c.archived_at is null) c left join private.clan_weekly_stats s on s.clan_id=c.id and s.week_start=v_week;
 return jsonb_build_object('my_clan',v_clan,'members',v_members,'join_requests',v_requests,'challenges',v_challenges,'leaderboard',v_leaderboard,'invitations',v_invitations,'week_start',v_week);
end
$function$;
revoke all on function private.get_clan_hub() from public,anon,authenticated;
