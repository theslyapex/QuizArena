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
- `20261211233110_friend_match_invitations`
- `20261211233233_lock_match_invitation_pairs`
- `20261211233548_question_provenance_and_authoritative_duel_engine`
- `20261211233615_harden_published_question_immutability`
- `20261211233645_expand_nasa_verified_question_bank`
- `20261211233849_tighten_question_publication_and_match_clock`
- `20261211233948_bound_match_question_timer`
- `20261211234011_lock_ever_published_question_content`
- `20261211234023_penalize_unanswered_duel_time_in_tiebreak`
- `20261211234332_index_verified_question_pool`
- `20261211234440_add_explanatory_source_evidence`
- `20261211234728_secure_question_admin_workflow`
- `20261212005401_quick_matchmaking_queue`
- `20261212005424_quick_matchmaking_heartbeat`
- `20261212005559_quick_matchmaking_active_match_guard`
- `20261212005840_battle_mode_multiplayer_engine` (no-op history entry)
- `20261212005847_battle_mode_multiplayer_engine`
- `20261212010109_battle_room_rpc_integer_arguments`
- `20261212010230_battle_unanswered_time_tiebreak`
- `20261212010715_async_friend_challenges`
- `20261212010733_async_challenge_option_order`
- `20261212010747_async_challenge_hide_question_explanations`
- `20261212011028_async_challenge_expiration`
- `20261212011044_async_challenge_expiration_return`
- `20261212011915_seasonal_leagues_and_ranked_points`
- `20261212011942_season_league_tier_snapshots`
- `20261212012215_season_league_and_reward_notifications`
- `20261212012234_season_league_persian_notification_labels`
- `20261212012255_restrict_internal_season_rollover`
- `20261212012310_season_league_fk_indexes_and_rls_tuning`
- `20261212012419_schedule_automatic_season_rollover`
- `20261212012643_add_missions_achievements_daily_login`
- `20261212012811_track_async_challenge_missions`
- `20261212013033_server_authoritative_xp_level_progression`
- `20261212013120_award_xp_for_async_challenges`
- `20261212013208_harden_progression_overview_rpc`

The original SQL source for the first three migrations was not present in the repository. Their exact historical versions are retained as guarded placeholders so the local migration history matches the live project. The complete reconstructed pre-security-fix schema is in `snapshots/20261212_live_schema_baseline.sql`. This is a catalog-derived reconstruction, not the byte-identical original SQL.

## Current database inventory

- 25 application tables in `public`
- RLS enabled on all 25 tables
- 28 RLS policies, with server-only tables intentionally policy-closed
- 69 indexes in `public` and 4 internal indexes in `private`
- 45 database functions and 8 application triggers, including private duel, invitation, question-admin, matchmaking and battle-room RPCs
- 3 private internal tables: the administrator registry, quick-matchmaking queue, and daily-login streaks

The tables `questions`, `question_options`, `match_questions`, `match_answers`, `question_sources`, and `knowledge_sources` intentionally have RLS enabled without client policies and no authenticated grants. Question text and answer keys are delivered only through the participant-checked match RPC. The admin interface uses narrowly scoped RPCs and does not grant direct table access.

## Question bank administration

The Flutter screen is available at `/admin/questions`. It supports listing questions, creating and editing draft/review records, attaching approved evidence, sending drafts to review, and publishing reviewed questions. The RPCs enforce administrator membership and run writes transactionally. Published content remains immutable.

Administrator membership is deliberately provisioned out-of-band. After the first trusted account has registered, run this once in the Supabase SQL Editor, replacing the email with the exact email of that account:

```sql
insert into private.question_admins (user_id, granted_by)
select id, id
from auth.users
where lower(email) = lower('YOUR_LOGIN_EMAIL')
on conflict (user_id) do nothing;
```

Check that exactly one row was inserted. Do not expose a self-service admin registration route, and do not add admin privileges based on a client-supplied profile field. To revoke access:

```sql
delete from private.question_admins
where user_id = (select id from auth.users where lower(email) = lower('YOUR_LOGIN_EMAIL'));
```

Only users in `private.question_admins` can call the admin RPCs. Anonymous callers are denied. Authenticated users receive no direct SELECT/INSERT/UPDATE/DELETE grants on the protected question tables.

## Security correction

The original live message SELECT and INSERT policies compared `cm.conversation_id` to itself, which is tautological. This could expose messages across conversations. The issue has been corrected on the live project and is represented by `migrations/20261211225739_fix_message_membership_policies.sql`.

## Avatar storage

The `avatars` bucket is public for profile image delivery, limited to 2 MB and JPEG/PNG/WebP. Authenticated users can upload and delete only objects under their own `<auth.uid()/>` folder. The profile table grants avatar-path updates, while XP, level and username remain server-managed.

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

## Verified question bank and duel engine

Editorial acceptance rules for future questions are documented in [QUESTION_BANK_GUIDE.md](QUESTION_BANK_GUIDE.md).

The live bank currently contains 16 Persian multiple-choice questions checked against official NASA primary-source pages. Each published question stores its source publisher, canonical URL, a short supporting excerpt, check timestamp, editorial review metadata, explanation, and four options with exactly one correct answer.

The initial source set is:
- [NASA Solar System Facts](https://science.nasa.gov/solar-system/solar-system-facts/)
- [NASA Earth Facts](https://science.nasa.gov/earth/facts/)
- [NASA International Space Station Facts](https://www.nasa.gov/international-space-station/space-station-facts-and-figures/)
- [NASA Moon Facts](https://science.nasa.gov/moon/facts/)
- [NASA Mars Facts](https://science.nasa.gov/mars/facts/)
- [NASA Jupiter Facts](https://science.nasa.gov/jupiter/jupiter-facts/)

Publication is blocked unless editorial review metadata exists, the explanation is substantive, there are exactly four options with exactly one correct answer, and at least one active approved primary source explicitly supports the answer. Source URLs must match an approved domain. Once a question has ever been published, its wording, explanation, options and evidence cannot be edited or deleted; corrections require a new question record/version. A source used by published questions cannot be deactivated.

A duel requires both participants to mark themselves ready. The server selects ten distinct published questions, stores their versions, starts a shared three-second countdown, and gives each question 15 seconds. The client never receives correctness flags. The answer RPC validates participant, active question, option ownership and server time, then calculates 100 base points plus up to 50 speed points for a correct answer; incorrect answers earn zero. Duplicate and late answers are rejected. The server finalizes the result and resolves ties by score, correct answers, then response time; unanswered question windows count as the full allotted time. Match results include explanations and source URLs.

The public RPCs are invoker wrappers delegating to non-exposed private security-definer routines with fixed search paths. Direct client access to question keys, match question assignments and answer records remains blocked by grants and RLS. The client polls the participant-checked state RPC once per second; match and player tables are also in the Realtime publication for future event-driven updates.

The initial 16-question set is intentionally limited to stable, directly verifiable astronomy and spaceflight facts. New topics should be added only after the same source review and publication gate.

Flutter CI treats analyzer errors and warnings as fatal while allowing info-level style notices (`flutter analyze --no-fatal-infos`).


## Quick matchmaking

The quick-duel entry point uses a private FIFO queue. Authenticated clients can only call the join, status, cancel, and acknowledge RPCs; the queue table itself has no client grants. A transaction-scoped advisory lock serializes pair creation, and a matched pair is inserted into the existing `duel` match flow with two player seats. The waiting client sends a status heartbeat every few seconds; entries that stop reporting for 45 seconds are removed before a new pairing. Match results, question selection, timers, and scoring continue to use the server-authoritative duel RPCs.


## Multiplayer Battle Mode

Battle rooms use the existing `matches` and `match_players` tables. A room has a unique six-character code, a capacity of 3–8 players, ten shared questions by default, and a 15-second server-controlled timer per question. Room creation, joining, and leaving are available only through authenticated RPCs. The creator receives the code from the create-room RPC; subsequent room state and code are returned only to enrolled participants through `get_match_state`.

A battle starts only after at least three players have joined and every participant has marked ready. The same authoritative question selection and answer validation engine is used for duels and battles; clients never receive answer keys. At completion, the server assigns placements by score, correct answers, and total response time. Exact ties share a placement and do not receive an arbitrary winner. The host can cancel a waiting room; other players can leave before the match starts.


## Asynchronous friend challenges

Accepted friends can send a seven-day asynchronous challenge. Each challenge stores one server-selected set of ten verified published questions, and both participants answer that same set independently. Each question has a server-enforced 20-second window once the participant starts their attempt; missed windows are recorded as unanswered and award no points. Correct answers use the duel scoring formula (100 base points plus up to 50 speed points). The challenge is finalized only after both attempts finish. The client receives only its current question and option IDs/text; correctness flags and explanations are not returned during play. Challenge state and answer mutations are exposed through authenticated invoker RPCs backed by private security-definer routines. The challenge list is participant-scoped by RLS, while question assignments, attempts and answer records have no direct client grants.


## Seasonal leagues and ranked points

The live project includes a 30-day rolling season system. New ranked duel/private and battle matches are assigned to the active season on the server. Completed duel/private matches award 3 points for a win, 1 for a draw and 0 for a loss. Battle placements award 5 points for first, 3 for second and 1 for other participants. Completed asynchronous friend challenges award 3/1/0 using the same server-calculated result.

Season standings are stored in `season_entries`; idempotent award ledgers prevent duplicate scoring. `player_leagues` stores each player's current and peak tier. At season close, players with at least five ranked matches qualify for tier calculation; at least ten eligible players are required for percentile-based promotions/demotions (top 5% Diamond, next 15% Platinum, next 25% Gold, next 30% Silver, remaining Bronze). The top three receive 1,000, 500 and 250 coins respectively through idempotent wallet transactions.

Season rollover is scheduled by Supabase Cron every five minutes and is also reconciled when the league overview is requested or a ranked match/challenge is created/completed. A new 30-day season is created automatically after the prior season closes. The app reads standings only through the authenticated `get_season_overview` RPC; season-entry and award tables have RLS enabled and no direct client grants.


## Missions, achievements and daily login rewards

The app's mission center is available at `/missions`. It presents daily missions, weekly missions, permanent achievements, progress bars, reward previews and a daily-login streak. The home screen links directly to the mission center.

Mission definitions are stored in `public.missions`; per-user progress is stored in `public.user_missions` with a period key so daily and weekly progress resets without overwriting permanent achievements. The server derives periods using the `Asia/Tehran` calendar. Daily missions roll over at Iran midnight; weekly missions roll over at the start of Monday in Iran time.

Completed duel and battle matches update mission progress through a database trigger. Completed asynchronous friend challenges have a separate trigger and count for both participants. The client cannot write mission progress or rewards directly. It reads the overview through `get_missions_overview` and claims rewards through authenticated RPCs. Reward claims lock the user's progress row, set `claimed_at` transactionally, update the wallet and profile XP, write idempotent wallet ledger entries, and create an in-app notification.

Daily login streaks are stored in the non-exposed `private.user_login_streaks` table. The `claim_daily_login_reward` RPC permits one claim per Iran calendar day, increments consecutive-day streaks, resets a broken streak to day one, and awards a weekly-cycle gem bonus on each seventh consecutive claim. No client-side timestamp or wallet amount is trusted.


## XP and player level progression

The progression engine is server-authoritative. Total XP is cumulative; the threshold for level N is 100 × (N−1) × N / 2. Level 2 begins at 100 XP, level 3 at 300 XP and level 4 at 600 XP. The current level and XP are updated together by the private award routine; clients cannot award XP or write level values.

Completed duel and battle matches grant XP based on participation, correct answers, placement and battle-mode participation. Completed asynchronous friend challenges grant both participants XP. Claimed mission XP uses the same award routine, so all sources update the same XP ledger and level calculation.

Milestone level rewards are automatically credited once at levels 5, 10, 20, 30, 50, 75 and 100. Reward amounts are 100, 250, 500, 800, 1,500, 2,500 and 5,000 coins respectively. Each XP award has a unique idempotency key and a private ledger record. The authenticated `get_progression_overview` RPC returns the player's total XP, current-level progress, next-level threshold, milestone rewards and the latest 20 XP ledger entries.


## Ranked and casual match separation

Seasonal league points are earned only through explicit ranked quick matchmaking. The `matches.is_ranked` flag defaults to false and is set to true only by the server-side quick matchmaking queue. Friend-invitation duels and private battle rooms remain casual and cannot be used to farm seasonal league points. Asynchronous friend challenges continue to grant their existing XP and mission progress, but no longer award seasonal league points or receive a season-bound expiry. Ranked duel scoring is 3 points for a win, 1 for a draw and 0 for a loss. The league screen and quick-match entry clearly explain this distinction.


## Skill-aware ranked matchmaking

Ranked quick matchmaking compares a server-derived skill score, not a client-supplied value. The score combines the player's current league tier with ranked points earned in the active season. The queue first prefers opponents within a narrow 200-point window, then widens the allowed difference by 250 points every 10 seconds, up to the full 5,000-point range after approximately 3 minutes and 10 seconds. When choosing among eligible opponents, the server selects the closest skill score first and uses queue age as the tie-breaker. Only recently active queue entries are eligible; the status RPC refreshes the heartbeat while the client polls. The client cannot submit or alter its rating, tier, queue timestamps or match result.


## Ranked match integrity and moderation

Completed ranked duels are evaluated by server-side integrity signals. The system records repeated opponent pairs in a rolling 24-hour window, unusually consistent winner patterns across recent meetings, a high share of correct answers submitted within 800 ms, and a high unanswered-question ratio. Each event stores the match, involved account IDs, severity and compact evidence metadata. These are review signals only; none of them automatically proves cheating or applies a penalty.

Players can report another participant after a completed match. The report RPC verifies that both accounts took part in that match and prevents duplicate reports by the same reporter for the same opponent and match. Match-linked reports are stored with the existing user report workflow.

The private moderation area exposes open integrity events, open player reports and active ranked restrictions only through moderator-checked RPCs. The moderator can mark an event as reviewing, confirmed or dismissed, resolve/dismiss reports, impose a ranked-matchmaking restriction from 1 to 720 hours, or revoke an active restriction. Restrictions apply only to ranked quick matchmaking, not casual friend duels or private battle rooms. Applying a restriction removes the account from the waiting ranked queue. No automatic account ban or wallet/XP penalty is applied by the detection engine.


Ranked duel screens send a server-validated presence heartbeat every 10 seconds while the match is in countdown or progress. Casual duels and group battle rooms do not retain presence records. A prolonged heartbeat gap (20 seconds or more) is recorded as a soft integrity signal, and a stale final heartbeat of 30 seconds or more is recorded when the ranked match completes. This helps moderation distinguish a temporary connection interruption or app exit from normal continuous play. Presence signals are evidence only and do not automatically change match results or penalize a player.


## Player appeals for ranked restrictions

Migration `20261212015610_player_ranked_restriction_appeals` adds a private appeal ledger linked to ranked-match restrictions. Players can read only their own disciplinary history through `get_my_match_discipline` and submit one appeal per active restriction through `submit_match_restriction_appeal`. The reason is required (20–2,000 characters); supporting evidence is optional (up to 4,000 characters).

Moderators see pending and reviewing appeals in `get_match_integrity_overview` and decide through `review_player_match_appeal`. Decisions are recorded with reviewer, timestamp and notes. Accepting an appeal atomically revokes the linked restriction; rejected or accepted appeals are final. A decision notification is sent to the player and opens the discipline history when tapped. The appeal table has RLS enabled and no direct client table privileges. Public RPCs are SECURITY INVOKER wrappers around private SECURITY DEFINER functions with explicit authentication/moderator checks.
