# Supabase backend

Project ref: `oohecycozozlhgfgcaea`  
Region: `eu-central-1` (Frankfurt)

## Live migration history

- `20261211224559_initial_game_schema`
- `20261211224618_secure_membership_rls_and_signup`
- `20261211224635_index_foreign_keys_and_common_queries`
- `20261211225739_fix_message_membership_policies`

The first three migration names and versions are recorded by Supabase, but their original SQL source files were not present in the repository. The file at `snapshots/20261212_live_schema_baseline.sql` is a reconstructed schema baseline generated from the live PostgreSQL catalog. It is not claimed to be byte-identical to those original migrations and is intended only for provisioning a fresh project.

## Current database inventory

- 22 application tables in `public`
- RLS enabled on all 22 tables
- 25 RLS policies
- 56 indexes
- 4 application routines across `public` and `private`
- 3 application triggers, including the auth user bootstrap trigger

The four tables `questions`, `question_options`, `match_questions`, and `match_answers` intentionally have RLS enabled without client policies. They are server-only until secure Edge Function access is implemented.

## Security correction

The original live message SELECT and INSERT policies compared `cm.conversation_id` to itself, which is always true. This could allow authenticated users to read or insert messages across conversations. The issue has been corrected on the live project and is represented by `migrations/20261211225739_fix_message_membership_policies.sql`.

## Safe deployment rules

- Do not apply `snapshots/20261212_live_schema_baseline.sql` to the existing live project.
- Use the baseline only on a fresh Supabase project, then apply subsequent migration files in version order.
- Never ship the Supabase service-role key in the Flutter app.
- Keep answer keys, authoritative match state, scoring and wallet mutations server-side.
