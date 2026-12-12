create or replace function private.cancel_queue_for_restricted_player()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 delete from private.quick_matchmaking_queue where user_id=new.user_id and status='waiting';
 return new;
end; $$;
revoke all on function private.cancel_queue_for_restricted_player() from public,anon,authenticated;
