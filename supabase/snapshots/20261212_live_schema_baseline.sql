-- LIVE SCHEMA BASELINE
-- Generated from Supabase project oohecycozozlhgfgcaea on 2026-12-12.
-- Reconstructed from the live catalog; NOT the byte-identical original migration source.
-- Intended for a fresh Supabase project only. Do not apply to the existing project.
-- Original live migration history:
-- 20261211224559 initial_game_schema
-- 20261211224618 secure_membership_rls_and_signup
-- 20261211224635 index_foreign_keys_and_common_queries
-- Supabase-managed auth/storage/realtime schemas are not recreated here.


create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;


create table public."profiles" (
  "user_id" uuid not null,
  "username" text not null,
  "display_name" text not null,
  "avatar_path" text,
  "bio" text default ''::text not null,
  "xp" bigint default 0 not null,
  "level" integer default 1 not null,
  "created_at" timestamptz default now() not null,
  "updated_at" timestamptz default now() not null
);

create table public."question_categories" (
  "id" uuid default gen_random_uuid() not null,
  "slug" text not null,
  "title_fa" text not null,
  "description_fa" text default ''::text not null,
  "sort_order" integer default 0 not null,
  "is_active" boolean default true not null,
  "created_at" timestamptz default now() not null
);

create table public."questions" (
  "id" uuid default gen_random_uuid() not null,
  "category_id" uuid not null,
  "prompt_fa" text not null,
  "explanation_fa" text default ''::text not null,
  "difficulty" smallint not null,
  "status" text default 'draft'::text not null,
  "source_title" text,
  "source_url" text,
  "content_version" integer default 1 not null,
  "created_at" timestamptz default now() not null,
  "updated_at" timestamptz default now() not null
);

create table public."question_options" (
  "id" uuid default gen_random_uuid() not null,
  "question_id" uuid not null,
  "option_key" smallint not null,
  "text_fa" text not null,
  "is_correct" boolean default false not null
);

create table public."seasons" (
  "id" uuid default gen_random_uuid() not null,
  "title_fa" text not null,
  "starts_at" timestamptz not null,
  "ends_at" timestamptz not null,
  "status" text default 'scheduled'::text not null,
  "created_at" timestamptz default now() not null
);

create table public."matches" (
  "id" uuid default gen_random_uuid() not null,
  "mode" text not null,
  "status" text default 'waiting'::text not null,
  "season_id" uuid,
  "created_by" uuid,
  "question_count" smallint default 10 not null,
  "starts_at" timestamptz,
  "ends_at" timestamptz,
  "winner_user_id" uuid,
  "result_payload" jsonb default '{}'::jsonb not null,
  "created_at" timestamptz default now() not null
);

create table public."match_players" (
  "match_id" uuid not null,
  "user_id" uuid not null,
  "seat" smallint not null,
  "score" integer default 0 not null,
  "correct_answers" smallint default 0 not null,
  "response_time_ms" bigint default 0 not null,
  "placement" smallint,
  "joined_at" timestamptz default now() not null
);

create table public."match_questions" (
  "match_id" uuid not null,
  "question_id" uuid not null,
  "position" smallint not null,
  "question_version" integer not null
);

create table public."match_answers" (
  "id" uuid default gen_random_uuid() not null,
  "match_id" uuid not null,
  "user_id" uuid not null,
  "question_id" uuid not null,
  "selected_option_id" uuid,
  "is_correct" boolean,
  "response_time_ms" integer,
  "answered_at" timestamptz default now() not null
);

create table public."friendships" (
  "id" uuid default gen_random_uuid() not null,
  "user_low" uuid not null,
  "user_high" uuid not null,
  "requested_by" uuid not null,
  "status" text default 'pending'::text not null,
  "created_at" timestamptz default now() not null,
  "updated_at" timestamptz default now() not null
);

create table public."conversations" (
  "id" uuid default gen_random_uuid() not null,
  "kind" text default 'direct'::text not null,
  "title" text,
  "created_by" uuid not null,
  "created_at" timestamptz default now() not null
);

create table public."conversation_members" (
  "conversation_id" uuid not null,
  "user_id" uuid not null,
  "joined_at" timestamptz default now() not null,
  "last_read_at" timestamptz,
  "is_muted" boolean default false not null
);

create table public."messages" (
  "id" uuid default gen_random_uuid() not null,
  "conversation_id" uuid not null,
  "sender_id" uuid not null,
  "body" text not null,
  "message_type" text default 'text'::text not null,
  "sticker_key" text,
  "created_at" timestamptz default now() not null,
  "edited_at" timestamptz
);

create table public."wallets" (
  "user_id" uuid not null,
  "coins" bigint default 0 not null,
  "gems" bigint default 0 not null,
  "updated_at" timestamptz default now() not null
);

create table public."wallet_transactions" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "currency" text not null,
  "amount" bigint not null,
  "reason" text not null,
  "reference_type" text,
  "reference_id" uuid,
  "idempotency_key" text,
  "metadata" jsonb default '{}'::jsonb not null,
  "created_at" timestamptz default now() not null
);

create table public."store_products" (
  "id" uuid default gen_random_uuid() not null,
  "sku" text not null,
  "title_fa" text not null,
  "description_fa" text default ''::text not null,
  "product_type" text not null,
  "price_amount" bigint not null,
  "price_currency" text default 'IRR'::text not null,
  "reward_coins" bigint default 0 not null,
  "reward_gems" bigint default 0 not null,
  "is_active" boolean default false not null,
  "created_at" timestamptz default now() not null
);

create table public."purchases" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "product_id" uuid not null,
  "provider" text not null,
  "provider_purchase_id" text not null,
  "status" text default 'pending'::text not null,
  "amount_paid" bigint,
  "currency" text default 'IRR'::text not null,
  "verified_at" timestamptz,
  "created_at" timestamptz default now() not null
);

create table public."inventory" (
  "user_id" uuid not null,
  "item_key" text not null,
  "quantity" integer default 1 not null,
  "acquired_at" timestamptz default now() not null
);

create table public."missions" (
  "id" uuid default gen_random_uuid() not null,
  "mission_key" text not null,
  "title_fa" text not null,
  "description_fa" text default ''::text not null,
  "mission_type" text not null,
  "target_value" integer not null,
  "reward_coins" bigint default 0 not null,
  "reward_gems" bigint default 0 not null,
  "starts_at" timestamptz,
  "ends_at" timestamptz,
  "is_active" boolean default true not null
);

create table public."user_missions" (
  "user_id" uuid not null,
  "mission_id" uuid not null,
  "progress" integer default 0 not null,
  "completed_at" timestamptz,
  "claimed_at" timestamptz,
  "updated_at" timestamptz default now() not null
);

create table public."notifications" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "notification_type" text not null,
  "title_fa" text not null,
  "body_fa" text default ''::text not null,
  "payload" jsonb default '{}'::jsonb not null,
  "is_read" boolean default false not null,
  "created_at" timestamptz default now() not null
);

create table public."user_reports" (
  "id" uuid default gen_random_uuid() not null,
  "reporter_id" uuid not null,
  "reported_user_id" uuid,
  "message_id" uuid,
  "reason" text not null,
  "details" text default ''::text not null,
  "status" text default 'open'::text not null,
  "created_at" timestamptz default now() not null
);

alter table public."conversation_members" add constraint "conversation_members_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE;

alter table public."conversation_members" add constraint "conversation_members_pkey" PRIMARY KEY (conversation_id, user_id);

alter table public."conversation_members" add constraint "conversation_members_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."conversations" add constraint "conversations_created_by_fkey" FOREIGN KEY (created_by) REFERENCES auth.users(id);

alter table public."conversations" add constraint "conversations_kind_check" CHECK (kind = ANY (ARRAY['direct'::text, 'group'::text]));

alter table public."conversations" add constraint "conversations_pkey" PRIMARY KEY (id);

alter table public."friendships" add constraint "friendships_check" CHECK (user_low < user_high);

alter table public."friendships" add constraint "friendships_check1" CHECK (requested_by = user_low OR requested_by = user_high);

alter table public."friendships" add constraint "friendships_pkey" PRIMARY KEY (id);

alter table public."friendships" add constraint "friendships_requested_by_fkey" FOREIGN KEY (requested_by) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."friendships" add constraint "friendships_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'accepted'::text, 'blocked'::text]));

alter table public."friendships" add constraint "friendships_user_high_fkey" FOREIGN KEY (user_high) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."friendships" add constraint "friendships_user_low_fkey" FOREIGN KEY (user_low) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."friendships" add constraint "friendships_user_low_user_high_key" UNIQUE (user_low, user_high);

alter table public."inventory" add constraint "inventory_pkey" PRIMARY KEY (user_id, item_key);

alter table public."inventory" add constraint "inventory_quantity_check" CHECK (quantity > 0);

alter table public."inventory" add constraint "inventory_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."match_answers" add constraint "match_answers_match_id_user_id_fkey" FOREIGN KEY (match_id, user_id) REFERENCES match_players(match_id, user_id) ON DELETE CASCADE;

alter table public."match_answers" add constraint "match_answers_match_id_user_id_question_id_key" UNIQUE (match_id, user_id, question_id);

alter table public."match_answers" add constraint "match_answers_pkey" PRIMARY KEY (id);

alter table public."match_answers" add constraint "match_answers_question_id_fkey" FOREIGN KEY (question_id) REFERENCES questions(id);

alter table public."match_answers" add constraint "match_answers_response_time_ms_check" CHECK (response_time_ms IS NULL OR response_time_ms >= 0);

alter table public."match_answers" add constraint "match_answers_selected_option_id_fkey" FOREIGN KEY (selected_option_id) REFERENCES question_options(id);

alter table public."match_players" add constraint "match_players_correct_answers_check" CHECK (correct_answers >= 0);

alter table public."match_players" add constraint "match_players_match_id_fkey" FOREIGN KEY (match_id) REFERENCES matches(id) ON DELETE CASCADE;

alter table public."match_players" add constraint "match_players_match_id_seat_key" UNIQUE (match_id, seat);

alter table public."match_players" add constraint "match_players_pkey" PRIMARY KEY (match_id, user_id);

alter table public."match_players" add constraint "match_players_response_time_ms_check" CHECK (response_time_ms >= 0);

alter table public."match_players" add constraint "match_players_score_check" CHECK (score >= 0);

alter table public."match_players" add constraint "match_players_seat_check" CHECK (seat >= 1 AND seat <= 8);

alter table public."match_players" add constraint "match_players_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."match_questions" add constraint "match_questions_match_id_fkey" FOREIGN KEY (match_id) REFERENCES matches(id) ON DELETE CASCADE;

alter table public."match_questions" add constraint "match_questions_match_id_question_id_key" UNIQUE (match_id, question_id);

alter table public."match_questions" add constraint "match_questions_pkey" PRIMARY KEY (match_id, "position");

alter table public."match_questions" add constraint "match_questions_position_check" CHECK ("position" >= 1 AND "position" <= 30);

alter table public."match_questions" add constraint "match_questions_question_id_fkey" FOREIGN KEY (question_id) REFERENCES questions(id);

alter table public."matches" add constraint "matches_check" CHECK (ends_at IS NULL OR starts_at IS NULL OR ends_at >= starts_at);

alter table public."matches" add constraint "matches_created_by_fkey" FOREIGN KEY (created_by) REFERENCES auth.users(id);

alter table public."matches" add constraint "matches_mode_check" CHECK (mode = ANY (ARRAY['duel'::text, 'battle'::text, 'private'::text, 'async'::text]));

alter table public."matches" add constraint "matches_pkey" PRIMARY KEY (id);

alter table public."matches" add constraint "matches_question_count_check" CHECK (question_count >= 5 AND question_count <= 30);

alter table public."matches" add constraint "matches_season_id_fkey" FOREIGN KEY (season_id) REFERENCES seasons(id);

alter table public."matches" add constraint "matches_status_check" CHECK (status = ANY (ARRAY['waiting'::text, 'countdown'::text, 'in_progress'::text, 'completed'::text, 'cancelled'::text, 'expired'::text]));

alter table public."matches" add constraint "matches_winner_user_id_fkey" FOREIGN KEY (winner_user_id) REFERENCES auth.users(id);

alter table public."messages" add constraint "messages_body_check" CHECK (char_length(body) >= 1 AND char_length(body) <= 2000);

alter table public."messages" add constraint "messages_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE;

alter table public."messages" add constraint "messages_message_type_check" CHECK (message_type = ANY (ARRAY['text'::text, 'sticker'::text, 'system'::text]));

alter table public."messages" add constraint "messages_pkey" PRIMARY KEY (id);

alter table public."messages" add constraint "messages_sender_id_fkey" FOREIGN KEY (sender_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."missions" add constraint "missions_mission_key_key" UNIQUE (mission_key);

alter table public."missions" add constraint "missions_mission_type_check" CHECK (mission_type = ANY (ARRAY['daily'::text, 'weekly'::text, 'seasonal'::text, 'achievement'::text]));

alter table public."missions" add constraint "missions_pkey" PRIMARY KEY (id);

alter table public."missions" add constraint "missions_reward_coins_check" CHECK (reward_coins >= 0);

alter table public."missions" add constraint "missions_reward_gems_check" CHECK (reward_gems >= 0);

alter table public."missions" add constraint "missions_target_value_check" CHECK (target_value > 0);

alter table public."notifications" add constraint "notifications_pkey" PRIMARY KEY (id);

alter table public."notifications" add constraint "notifications_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."profiles" add constraint "profiles_bio_check" CHECK (char_length(bio) <= 160);

alter table public."profiles" add constraint "profiles_display_name_check" CHECK (char_length(display_name) >= 1 AND char_length(display_name) <= 32);

alter table public."profiles" add constraint "profiles_level_check" CHECK (level >= 1);

alter table public."profiles" add constraint "profiles_pkey" PRIMARY KEY (user_id);

alter table public."profiles" add constraint "profiles_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."profiles" add constraint "profiles_username_check" CHECK (char_length(username) >= 3 AND char_length(username) <= 24);

alter table public."profiles" add constraint "profiles_username_key" UNIQUE (username);

alter table public."profiles" add constraint "profiles_xp_check" CHECK (xp >= 0);

alter table public."purchases" add constraint "purchases_pkey" PRIMARY KEY (id);

alter table public."purchases" add constraint "purchases_product_id_fkey" FOREIGN KEY (product_id) REFERENCES store_products(id);

alter table public."purchases" add constraint "purchases_provider_check" CHECK (provider = ANY (ARRAY['cafebazaar'::text, 'myket'::text, 'other'::text]));

alter table public."purchases" add constraint "purchases_provider_provider_purchase_id_key" UNIQUE (provider, provider_purchase_id);

alter table public."purchases" add constraint "purchases_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'verified'::text, 'rejected'::text, 'refunded'::text]));

alter table public."purchases" add constraint "purchases_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."question_categories" add constraint "question_categories_pkey" PRIMARY KEY (id);

alter table public."question_categories" add constraint "question_categories_slug_key" UNIQUE (slug);

alter table public."question_options" add constraint "question_options_option_key_check" CHECK (option_key >= 1 AND option_key <= 4);

alter table public."question_options" add constraint "question_options_pkey" PRIMARY KEY (id);

alter table public."question_options" add constraint "question_options_question_id_fkey" FOREIGN KEY (question_id) REFERENCES questions(id) ON DELETE CASCADE;

alter table public."question_options" add constraint "question_options_question_id_option_key_key" UNIQUE (question_id, option_key);

alter table public."questions" add constraint "questions_category_id_fkey" FOREIGN KEY (category_id) REFERENCES question_categories(id);

alter table public."questions" add constraint "questions_content_version_check" CHECK (content_version > 0);

alter table public."questions" add constraint "questions_difficulty_check" CHECK (difficulty >= 1 AND difficulty <= 5);

alter table public."questions" add constraint "questions_pkey" PRIMARY KEY (id);

alter table public."questions" add constraint "questions_status_check" CHECK (status = ANY (ARRAY['draft'::text, 'review'::text, 'published'::text, 'retired'::text]));

alter table public."seasons" add constraint "seasons_check" CHECK (ends_at > starts_at);

alter table public."seasons" add constraint "seasons_pkey" PRIMARY KEY (id);

alter table public."seasons" add constraint "seasons_status_check" CHECK (status = ANY (ARRAY['scheduled'::text, 'active'::text, 'finished'::text]));

alter table public."store_products" add constraint "store_products_pkey" PRIMARY KEY (id);

alter table public."store_products" add constraint "store_products_price_amount_check" CHECK (price_amount >= 0);

alter table public."store_products" add constraint "store_products_product_type_check" CHECK (product_type = ANY (ARRAY['gem_pack'::text, 'coin_pack'::text, 'vip'::text, 'cosmetic'::text, 'battle_pass'::text]));

alter table public."store_products" add constraint "store_products_reward_coins_check" CHECK (reward_coins >= 0);

alter table public."store_products" add constraint "store_products_reward_gems_check" CHECK (reward_gems >= 0);

alter table public."store_products" add constraint "store_products_sku_key" UNIQUE (sku);

alter table public."user_missions" add constraint "user_missions_mission_id_fkey" FOREIGN KEY (mission_id) REFERENCES missions(id) ON DELETE CASCADE;

alter table public."user_missions" add constraint "user_missions_pkey" PRIMARY KEY (user_id, mission_id);

alter table public."user_missions" add constraint "user_missions_progress_check" CHECK (progress >= 0);

alter table public."user_missions" add constraint "user_missions_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."user_reports" add constraint "user_reports_details_check" CHECK (char_length(details) <= 1000);

alter table public."user_reports" add constraint "user_reports_message_id_fkey" FOREIGN KEY (message_id) REFERENCES messages(id) ON DELETE SET NULL;

alter table public."user_reports" add constraint "user_reports_pkey" PRIMARY KEY (id);

alter table public."user_reports" add constraint "user_reports_reason_check" CHECK (reason = ANY (ARRAY['spam'::text, 'abuse'::text, 'cheating'::text, 'inappropriate_content'::text, 'other'::text]));

alter table public."user_reports" add constraint "user_reports_reported_user_id_fkey" FOREIGN KEY (reported_user_id) REFERENCES auth.users(id) ON DELETE SET NULL;

alter table public."user_reports" add constraint "user_reports_reporter_id_fkey" FOREIGN KEY (reporter_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."user_reports" add constraint "user_reports_status_check" CHECK (status = ANY (ARRAY['open'::text, 'reviewing'::text, 'resolved'::text, 'dismissed'::text]));

alter table public."wallet_transactions" add constraint "wallet_transactions_amount_check" CHECK (amount <> 0);

alter table public."wallet_transactions" add constraint "wallet_transactions_currency_check" CHECK (currency = ANY (ARRAY['coins'::text, 'gems'::text]));

alter table public."wallet_transactions" add constraint "wallet_transactions_idempotency_key_key" UNIQUE (idempotency_key);

alter table public."wallet_transactions" add constraint "wallet_transactions_pkey" PRIMARY KEY (id);

alter table public."wallet_transactions" add constraint "wallet_transactions_reason_check" CHECK (reason = ANY (ARRAY['match_reward'::text, 'mission_reward'::text, 'purchase'::text, 'admin_adjustment'::text, 'refund'::text, 'season_reward'::text]));

alter table public."wallet_transactions" add constraint "wallet_transactions_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

alter table public."wallets" add constraint "wallets_coins_check" CHECK (coins >= 0);

alter table public."wallets" add constraint "wallets_gems_check" CHECK (gems >= 0);

alter table public."wallets" add constraint "wallets_pkey" PRIMARY KEY (user_id);

alter table public."wallets" add constraint "wallets_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

CREATE INDEX conversation_members_user_idx ON public.conversation_members USING btree (user_id);

CREATE INDEX conversations_created_by_idx ON public.conversations USING btree (created_by);

CREATE INDEX friendships_requested_by_idx ON public.friendships USING btree (requested_by);

CREATE INDEX friendships_user_high_idx ON public.friendships USING btree (user_high);

CREATE INDEX match_answers_question_idx ON public.match_answers USING btree (question_id);

CREATE INDEX match_answers_selected_option_idx ON public.match_answers USING btree (selected_option_id);

CREATE INDEX match_players_user_idx ON public.match_players USING btree (user_id);

CREATE INDEX match_questions_question_idx ON public.match_questions USING btree (question_id);

CREATE INDEX matches_created_by_idx ON public.matches USING btree (created_by);

CREATE INDEX matches_season_idx ON public.matches USING btree (season_id);

CREATE INDEX matches_winner_idx ON public.matches USING btree (winner_user_id);

CREATE INDEX messages_conversation_created_idx ON public.messages USING btree (conversation_id, created_at DESC);

CREATE INDEX messages_sender_idx ON public.messages USING btree (sender_id);

CREATE INDEX notifications_user_created_idx ON public.notifications USING btree (user_id, created_at DESC);

CREATE INDEX purchases_product_idx ON public.purchases USING btree (product_id);

CREATE INDEX purchases_user_created_idx ON public.purchases USING btree (user_id, created_at DESC);

CREATE UNIQUE INDEX question_one_correct_option_idx ON public.question_options USING btree (question_id) WHERE is_correct;

CREATE INDEX questions_category_idx ON public.questions USING btree (category_id);

CREATE INDEX user_missions_mission_idx ON public.user_missions USING btree (mission_id);

CREATE INDEX user_reports_message_idx ON public.user_reports USING btree (message_id);

CREATE INDEX user_reports_reported_user_idx ON public.user_reports USING btree (reported_user_id);

CREATE INDEX user_reports_reporter_idx ON public.user_reports USING btree (reporter_id);

CREATE INDEX wallet_transactions_user_created_idx ON public.wallet_transactions USING btree (user_id, created_at DESC);

alter table public."profiles" enable row level security;

alter table public."question_categories" enable row level security;

alter table public."questions" enable row level security;

alter table public."question_options" enable row level security;

alter table public."seasons" enable row level security;

alter table public."matches" enable row level security;

alter table public."match_players" enable row level security;

alter table public."match_questions" enable row level security;

alter table public."match_answers" enable row level security;

alter table public."friendships" enable row level security;

alter table public."conversations" enable row level security;

alter table public."conversation_members" enable row level security;

alter table public."messages" enable row level security;

alter table public."wallets" enable row level security;

alter table public."wallet_transactions" enable row level security;

alter table public."store_products" enable row level security;

alter table public."purchases" enable row level security;

alter table public."inventory" enable row level security;

alter table public."missions" enable row level security;

alter table public."user_missions" enable row level security;

alter table public."notifications" enable row level security;

alter table public."user_reports" enable row level security;

create policy "members can see other members in their conversations" on public."conversation_members" as permissive for select to "authenticated" using (private.is_conversation_member(conversation_id));

create policy "conversation members can read conversations" on public."conversations" as permissive for select to "authenticated" using (private.is_conversation_member(id));

create policy "participants can read friendships" on public."friendships" as permissive for select to "authenticated" using (((( SELECT auth.uid() AS uid) = user_low) OR (( SELECT auth.uid() AS uid) = user_high)));

create policy "players can send friend requests" on public."friendships" as permissive for insert to "authenticated" with check (((requested_by = ( SELECT auth.uid() AS uid)) AND ((( SELECT auth.uid() AS uid) = user_low) OR (( SELECT auth.uid() AS uid) = user_high)) AND (status = 'pending'::text)));

create policy "recipient can respond to friend requests" on public."friendships" as permissive for update to "authenticated" using (((( SELECT auth.uid() AS uid) =
CASE
    WHEN (requested_by = user_low) THEN user_high
    ELSE user_low
END) AND (status = 'pending'::text))) with check (((( SELECT auth.uid() AS uid) =
CASE
    WHEN (requested_by = user_low) THEN user_high
    ELSE user_low
END) AND (status = ANY (ARRAY['accepted'::text, 'blocked'::text]))));

create policy "players can view their own inventory" on public."inventory" as permissive for select to "authenticated" using ((user_id = ( SELECT auth.uid() AS uid)));

create policy "players can view participants in their matches" on public."match_players" as permissive for select to "authenticated" using (private.is_match_player(match_id));

create policy "players can view matches they joined" on public."matches" as permissive for select to "authenticated" using (private.is_match_player(id));

create policy "conversation members can read messages" on public."messages" as permissive for select to "authenticated" using ((EXISTS ( SELECT 1
   FROM conversation_members cm
  WHERE ((cm.conversation_id = cm.conversation_id) AND (cm.user_id = ( SELECT auth.uid() AS uid))))));

create policy "members can send messages as themselves" on public."messages" as permissive for insert to "authenticated" with check (((sender_id = ( SELECT auth.uid() AS uid)) AND (EXISTS ( SELECT 1
   FROM conversation_members cm
  WHERE ((cm.conversation_id = cm.conversation_id) AND (cm.user_id = ( SELECT auth.uid() AS uid)))))));

create policy "senders can edit their own messages" on public."messages" as permissive for update to "authenticated" using ((sender_id = ( SELECT auth.uid() AS uid))) with check ((sender_id = ( SELECT auth.uid() AS uid)));

create policy "active missions are visible" on public."missions" as permissive for select to "authenticated" using ((is_active = true));

create policy "players can mark their own notifications read" on public."notifications" as permissive for update to "authenticated" using ((user_id = ( SELECT auth.uid() AS uid))) with check ((user_id = ( SELECT auth.uid() AS uid)));

create policy "players can view their own notifications" on public."notifications" as permissive for select to "authenticated" using ((user_id = ( SELECT auth.uid() AS uid)));

create policy "players update their own public profile" on public."profiles" as permissive for update to "authenticated" using ((( SELECT auth.uid() AS uid) = user_id)) with check ((( SELECT auth.uid() AS uid) = user_id));

create policy "profiles are visible to signed-in players" on public."profiles" as permissive for select to "authenticated" using (true);

create policy "players can view their own purchases" on public."purchases" as permissive for select to "authenticated" using ((user_id = ( SELECT auth.uid() AS uid)));

create policy "active question categories are readable" on public."question_categories" as permissive for select to "anon", "authenticated" using ((is_active = true));

create policy "seasons are readable" on public."seasons" as permissive for select to "authenticated" using (true);

create policy "active products are visible" on public."store_products" as permissive for select to "anon", "authenticated" using ((is_active = true));

create policy "players can view their own mission progress" on public."user_missions" as permissive for select to "authenticated" using ((user_id = ( SELECT auth.uid() AS uid)));

create policy "players can submit reports" on public."user_reports" as permissive for insert to "authenticated" with check ((reporter_id = ( SELECT auth.uid() AS uid)));

create policy "players can view reports they submitted" on public."user_reports" as permissive for select to "authenticated" using ((reporter_id = ( SELECT auth.uid() AS uid)));

create policy "players can view their own wallet history" on public."wallet_transactions" as permissive for select to "authenticated" using ((user_id = ( SELECT auth.uid() AS uid)));

create policy "players can view their own wallet" on public."wallets" as permissive for select to "authenticated" using ((user_id = ( SELECT auth.uid() AS uid)));

CREATE OR REPLACE FUNCTION private.handle_new_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  candidate_username text;
  chosen_display_name text;
begin
  candidate_username := lower(regexp_replace(coalesce(new.raw_user_meta_data ->> 'username', ''), '[^a-zA-Z0-9_]', '', 'g'));
  chosen_display_name := left(coalesce(nullif(new.raw_user_meta_data ->> 'display_name', ''), 'بازیکن'), 32);

  if char_length(candidate_username) < 3 or char_length(candidate_username) > 24
     or exists (select 1 from public.profiles p where p.username = candidate_username) then
    candidate_username := 'player_' || substr(replace(new.id::text, '-', ''), 1, 16);
  end if;

  begin
    insert into public.profiles(user_id, username, display_name)
    values (new.id, candidate_username, chosen_display_name);
  exception when unique_violation then
    insert into public.profiles(user_id, username, display_name)
    values (new.id, 'player_' || substr(md5(new.id::text || clock_timestamp()::text), 1, 16), chosen_display_name);
  end;

  insert into public.wallets(user_id) values (new.id) on conflict do nothing;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.is_conversation_member(p_conversation_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1
    from public.conversation_members cm
    where cm.conversation_id = p_conversation_id
      and cm.user_id = auth.uid()
  );
$function$;

CREATE OR REPLACE FUNCTION private.is_match_player(p_match_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1
    from public.match_players mp
    where mp.match_id = p_match_id
      and mp.user_id = auth.uid()
  );
$function$;

CREATE OR REPLACE FUNCTION public.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$;

CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION private.handle_new_user();

CREATE TRIGGER friendships_set_updated_at BEFORE UPDATE ON friendships FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER profiles_set_updated_at BEFORE UPDATE ON profiles FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- SECURITY REVIEW: the live SELECT and INSERT policies on public.messages
-- currently compare cm.conversation_id to itself (tautology). See
-- supabase/migrations/20261212020000_fix_message_membership_policies.sql.
-- Apply the corrective migration to the live project before enabling user messaging.
