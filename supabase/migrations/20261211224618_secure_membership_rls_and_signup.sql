-- Historical migration placeholder.
-- Original SQL source was not available in the repository.
-- The reconstructed baseline contains the current RLS policies, helper
-- functions, and auth bootstrap trigger.
do $$
begin
  if to_regprocedure('private.handle_new_user()') is null
     or to_regprocedure('private.is_match_player(uuid)') is null then
    raise exception 'Quiz Arena baseline security routines are missing.';
  end if;
end
$$;
