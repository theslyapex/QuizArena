-- The season rollover routine is internal to server-side functions and triggers.
revoke all on function private.ensure_current_season() from public,anon,authenticated;
