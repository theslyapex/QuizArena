-- Players may edit only their display name and biography.
-- Competitive progression and identity fields stay server-managed.
grant update (display_name, bio) on table public.profiles to authenticated;
