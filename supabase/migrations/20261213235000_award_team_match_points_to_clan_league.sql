-- Add completed head-to-head team matches to the weekly clan league.
create or replace function private.finalize_clan_team_match()
returns trigger language plpgsql security definer set search_path='' as $$
declare
 v_team private.clan_team_matches%rowtype;
 v_a bigint; v_b bigint; v_winner uuid;
 v_week date:=date_trunc('week',now() at time zone 'Asia/Tehran')::date;
 v_points_a integer; v_points_b integer;
begin
 if old.status='completed' or new.status<>'completed' then return new; end if;
 select * into v_team from private.clan_team_matches where match_id=new.id;
 if not found then return new; end if;
 select coalesce(sum(mp.score) filter(where x.clan_id=v_team.clan_a_id),0),
        coalesce(sum(mp.score) filter(where x.clan_id=v_team.clan_b_id),0)
 into v_a,v_b from private.clan_team_match_players x
 join public.match_players mp on mp.match_id=x.match_id and mp.user_id=x.user_id where x.match_id=new.id;
 if v_a>v_b then v_winner:=v_team.clan_a_id; v_points_a:=10; v_points_b:=3;
 elsif v_b>v_a then v_winner:=v_team.clan_b_id; v_points_a:=3; v_points_b:=10;
 else v_points_a:=5; v_points_b:=5; end if;
 update private.clan_team_matches set clan_a_score=v_a,clan_b_score=v_b,winner_clan_id=v_winner where match_id=new.id;
 insert into private.clan_weekly_stats(clan_id,week_start,points,wins,matches)
 values(v_team.clan_a_id,v_week,v_points_a,case when v_winner=v_team.clan_a_id then 1 else 0 end,1)
 on conflict(clan_id,week_start) do update set
 points=private.clan_weekly_stats.points+excluded.points,
 wins=private.clan_weekly_stats.wins+excluded.wins,
 matches=private.clan_weekly_stats.matches+1,updated_at=now();
 insert into private.clan_weekly_stats(clan_id,week_start,points,wins,matches)
 values(v_team.clan_b_id,v_week,v_points_b,case when v_winner=v_team.clan_b_id then 1 else 0 end,1)
 on conflict(clan_id,week_start) do update set
 points=private.clan_weekly_stats.points+excluded.points,
 wins=private.clan_weekly_stats.wins+excluded.wins,
 matches=private.clan_weekly_stats.matches+1,updated_at=now();
 insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
 select cm.user_id,'clan_team_match_result','نتیجه مسابقه تیمی مشخص شد',
  case when v_winner is null then 'مسابقه تیمی به تساوی رسید و ۵ امتیاز به کلن شما اضافه شد.'
       when v_winner=cm.clan_id then 'کلن شما پیروز شد و ۱۰ امتیاز لیگ تیمی گرفت!'
       else 'کلن شما در مسابقه تیمی ۳ امتیاز مشارکت گرفت.' end,
  jsonb_build_object('match_id',new.id,'winner_clan_id',v_winner,'clan_a_score',v_a,'clan_b_score',v_b,
    'clan_a_league_points',v_points_a,'clan_b_league_points',v_points_b)
 from private.clan_members cm where cm.left_at is null
 and cm.clan_id in (v_team.clan_a_id,v_team.clan_b_id);
 return new;
end $$;
revoke all on function private.finalize_clan_team_match() from public,anon,authenticated;
