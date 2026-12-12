
create or replace function private.guard_clan_championship_minimum_roster()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_members integer;
begin
 if old.left_at is null and new.left_at is not null
  and exists(
   select 1 from private.clan_championship_entries e
   join private.clan_championships c on c.id=e.championship_id
   where e.clan_id=old.clan_id and c.status in ('registration','in_progress')
  ) then
  select count(*) into v_members from private.clan_members
   where clan_id=old.clan_id and left_at is null and user_id<>old.user_id;
  if v_members<2 then
   raise exception 'A clan registered in the championship must keep at least two active members';
  end if;
 end if;
 return new;
end $$;
drop trigger if exists guard_clan_championship_minimum_roster on private.clan_members;
create trigger guard_clan_championship_minimum_roster
before update of left_at on private.clan_members
for each row execute function private.guard_clan_championship_minimum_roster();
revoke all on function private.guard_clan_championship_minimum_roster() from public,anon,authenticated;
