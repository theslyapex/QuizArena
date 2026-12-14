-- Allow signed-in players to call the internal mission reward claim function.
-- The function itself validates auth.uid(), mission completion, period and duplicate claims.
grant execute on function private.claim_mission_reward(uuid, date) to authenticated;
