-- Players may edit only their display name and biography.
-- XP, level, username, avatar_path and ownership stay server-managed.
grant update (display_name, bio) on table public.profiles to authenticated;
