-- Historical migration placeholder.
-- Original SQL source was not available in the repository.
-- The reconstructed baseline contains the current constraints and indexes.
do $$
begin
  if to_regclass('public.matches') is null
     or to_regclass('public.messages') is null then
    raise exception 'Quiz Arena baseline tables are missing.';
  end if;
end
$$;
