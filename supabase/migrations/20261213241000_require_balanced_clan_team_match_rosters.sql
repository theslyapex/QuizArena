-- Ensure direct clan matches are balanced 2v2, 3v3, or 4v4.
create or replace function private.guard_clan_team_match_start()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_team private.clan_team_matches%rowtype; v_a integer; v_b integer;
begin
 if new.status<>'countdown' or old.status='countdown' then return new; end if;
 select * into v_team from private.clan_team_matches where match_id=new.id;
 if not found then return new; end if;
 select count(*) filter(where clan_id=v_team.clan_a_id),count(*) filter(where clan_id=v_team.clan_b_id)
 into v_a,v_b from private.clan_team_match_players where match_id=new.id;
 if v_a<2 or v_b<2 then raise exception 'A clan team match requires at least two players on each side' using errcode='23514'; end if;
 if v_a<>v_b then raise exception 'Clan team sizes must be equal before the match starts' using errcode='23514'; end if;
 if v_a>4 or v_b>4 then raise exception 'A team can have at most four players'; end if;
 return new;
end $$;
revoke all on function private.guard_clan_team_match_start() from public,anon,authenticated;
