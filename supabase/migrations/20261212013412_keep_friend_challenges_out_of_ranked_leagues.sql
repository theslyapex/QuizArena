-- Friend challenges still grant XP and mission progress, but do not affect seasonal league standings.
create or replace function private.assign_async_challenge_season()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 new.season_id:=null;
 return new;
end; $$;
revoke all on function private.assign_async_challenge_season() from public,anon,authenticated;

create or replace function private.award_completed_async_challenge_points()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 return new;
end; $$;
revoke all on function private.award_completed_async_challenge_points() from public,anon,authenticated;