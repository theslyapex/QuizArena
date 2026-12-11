-- Historical migration placeholder.
-- The original SQL source was not available when this repository was created.
-- The reconstructed live schema is stored in:
--   supabase/snapshots/20261212_live_schema_baseline.sql
-- On a fresh project, apply that snapshot first, then mark this historical
-- version as applied with Supabase CLI migration repair.
do $$
begin
  if to_regclass('public.profiles') is null
     or to_regclass('public.matches') is null then
    raise exception 'Quiz Arena baseline snapshot must be applied before migration history repair.';
  end if;
end
$$;
