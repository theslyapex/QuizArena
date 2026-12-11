# Supabase backend

Project ref: `oohecycozozlhgfgcaea`  
Region: `eu-central-1`

The live project currently contains three applied migrations:

- `20261211224559_initial_game_schema`
- `20261211224618_secure_membership_rls_and_signup`
- `20261211224635_index_foreign_keys_and_common_queries`

The database currently has 22 public tables, RLS enabled on all of them, 25 policies, 56 indexes and 3 triggers.

**Migration source recovery is pending.** These migrations were originally applied directly to the hosted project before this repository existed. Do not run a reconstructed schema against the live project. Before creating a fresh environment, recover and commit the exact SQL source for these three versions, then verify it against the live schema. In particular, preserve the intentional server-only RLS configuration on question and answer tables.
