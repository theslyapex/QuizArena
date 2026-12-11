-- Restrict client writes to the exact columns needed by friend requests.
revoke insert on table public.friendships from authenticated;
grant insert (user_low, user_high, requested_by, status)
on table public.friendships to authenticated;

grant update (status) on table public.friendships to authenticated;
grant delete on table public.friendships to authenticated;
