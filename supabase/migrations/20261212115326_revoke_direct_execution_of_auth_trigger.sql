-- This SECURITY DEFINER function is intended to run only as the auth.users
-- trigger. PostgreSQL checks EXECUTE when the trigger is created, not each
-- time the existing trigger fires, so remove direct role-level EXECUTE grants.
REVOKE ALL ON FUNCTION private.handle_new_user() FROM PUBLIC, anon, authenticated;
