-- Allow authenticated users to execute the daily login reward helper.
-- The helper remains SECURITY DEFINER and derives the user exclusively from auth.uid().
-- The public wrapper remains SECURITY INVOKER; anonymous execution stays revoked.

revoke all on function private.claim_daily_login_reward() from public, anon, authenticated;
grant execute on function private.claim_daily_login_reward() to authenticated;

revoke all on function public.claim_daily_login_reward() from public, anon;
grant execute on function public.claim_daily_login_reward() to authenticated;
