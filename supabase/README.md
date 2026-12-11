# Supabase backend

Project ref: `oohecycozozlhgfgcaea`  
Region: `eu-central-1` (Frankfurt)

## Live migration history

- `20261211224559_initial_game_schema`
- `20261211224618_secure_membership_rls_and_signup`
- `20261211224635_index_foreign_keys_and_common_queries`
- `20261211225739_fix_message_membership_policies`
- `20261211230917_profile_edit_permissions`
- `20261211231211_avatar_storage_and_profile_path`
- `20261211231346_friendship_removal_and_realtime`
- `20261211231457_friendship_column_permissions`
- `20261211231558_private_online_presence_channel`
- `20261211231830_direct_chat_and_read_receipts`
- `20261211231955_chat_image_attachments`
- `20261211232041_chat_read_receipt_realtime`
- `20261211232227_chat_message_notifications`
- `20261211232319_chat_rpc_security_hardening`
- `20261211232358_chat_send_requires_active_friendship`
- `20261212103000_friend_match_invitations`
- `20261212103100_lock_match_invitation_pairs`

The original SQL source for the first three migrations was not present in the repository. Their exact historical versions are retained as guarded placeholders so the local migration history matches the live project. The complete reconstructed pre-security-fix schema is in `snapshots/20261212_live_schema_baseline.sql`. This is a catalog-derived reconstruction, not the byte-identical original SQL.

## Current database inventory

- 22 application tables in `public`
- RLS enabled on all 22 tables
- 25 RLS policies
- 56 indexes
- 4 application routines across `public` and `private`
- 3 application triggers, including the auth user bootstrap trigger

The tables `questions`, `question_options`, `match_questions`, and `match_answers` intentionally have RLS enabled without client policies. They are server-only until secure Edge Function access is implemented.

## Security correction

The original live message SELECT and INSERT policies compared `cm.conversation_id` to itself, which is tautological. This could expose messages across conversations. The issue has been corrected on the live project and is represented by `migrations/20261211225739_fix_message_membership_policies.sql`.

## Avatar storage

The `avatars` bucket is public for profile image delivery, limited to 2 MB and JPEG/PNG/WebP. Authenticated users can upload and delete only objects under their own `<auth.uid()>/` folder. The profile table grants avatar-path updates, while XP, level and username remain server-managed.

## Fresh-project bootstrap

The baseline snapshot represents the schema after the first three historical migrations and before the message-policy correction.

1. Create a fresh Supabase project and open its SQL Editor.
2. Execute `snapshots/20261212_live_schema_baseline.sql` once.
3. In a linked local Supabase CLI project, mark the three historical versions as applied:
   ```bash
   supabase migration repair --status applied 20261211224559 20261211224618 20261211224635
   ```
4. Run `supabase db push` to apply the message-policy correction and later migrations.

Do not run the baseline snapshot against the existing live project. The guarded historical placeholder files are not replacements for the snapshot and should not be used to bootstrap an empty database.

## Safe deployment rules

- Keep the live migration history and filenames in sync.
- Never ship the Supabase service-role key in the Flutter app.
- Keep answer keys, authoritative match state, scoring and wallet mutations server-side.


## Friendships

Friend requests use the canonical `user_low` / `user_high` pair and the authenticated sender identity. Only the recipient can change a pending request's status. Either participant can delete a request or accepted friendship. Authenticated clients can insert only the four request columns, update only `status`, and delete rows allowed by RLS. The table is included in `supabase_realtime` for live social updates.


## Online presence

The `quiz-arena:online` Realtime topic is private. Only authenticated users can join and publish presence on this exact topic through policies on `realtime.messages`. The client uses its authenticated user ID as the presence key and sends only a minimal online marker.


## Direct chat

Direct conversations are opened through the invoker RPC `public.open_direct_conversation(uuid)`, which delegates to a non-exposed `private` security-definer routine. The private routine validates the authenticated user and accepted friendship, creates exactly two memberships atomically, and reuses an existing direct conversation. Execute is restricted to authenticated users. Members can update only their own `last_read_at` cursor. Sending a direct message additionally requires the friendship to remain accepted; existing history remains readable if the friendship ends. The `messages` table is included in `supabase_realtime` for message updates.

Chat images use the private `chat-attachments` Storage bucket (5 MB; JPEG, PNG, WebP). Object paths follow `<conversation_id>/<auth.uid()>/<unique-file>`. Storage policies require conversation membership for reads and uploads, and only the uploader can delete their object. Message rows store the private object path, not a public URL.


## Private chat notifications

A database trigger writes a notification for the other participant whenever a direct message, sticker or image is sent. The trigger runs through a non-exposed `private` schema function with a fixed search path. Authenticated users can read only their own notifications and update only the `is_read` field. The notifications table is in `supabase_realtime` for live in-app updates. This is an in-app notification feed; remote push delivery still requires a push provider and device-token registration.


## Friend match invitations

Accepted friends can send a two-minute duel invitation. Invitations are stored in `match_invitations`, readable only by the two participants, and updated through Realtime. Clients cannot insert or change invitation state directly; the exposed invoker RPCs delegate to private security-definer routines that validate friendship and ownership. Accepting an invitation atomically creates a duel match and its two player seats. Declines, cancellations, duplicate pending invitations and expired invitations are handled server-side.

The current question bank has no published questions yet. Therefore accepting an invitation creates the authoritative duel lobby in `waiting` state, but gameplay cannot begin until reviewed questions are published and the secure question/answer flow is implemented. No client-side scoring or answer-key access is enabled by this migration.
