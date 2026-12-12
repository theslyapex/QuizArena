create or replace function private.track_async_challenge_xp()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_user uuid;
begin
 if old.status='completed' or new.status<>'completed' then return new; end if;
 foreach v_user in array array[new.challenger_user_id,new.challenged_user_id] loop
  perform private.award_xp(v_user,30,'async_challenge_completed','async_challenge',new.id,
   'async-challenge-xp:'||new.id::text||':'||v_user::text);
 end loop;
 return new;
end; $$;
revoke all on function private.track_async_challenge_xp() from public,anon,authenticated;
drop trigger if exists async_challenges_award_xp on public.async_challenges;
create trigger async_challenges_award_xp after update of status on public.async_challenges
for each row execute function private.track_async_challenge_xp();