-- Cover new foreign keys and avoid per-row auth.uid() evaluation in participant RLS.
create index if not exists async_challenges_season_idx on public.async_challenges(season_id) where season_id is not null;
create index if not exists season_entries_user_idx on public.season_entries(user_id);
create index if not exists player_leagues_last_season_idx on public.player_leagues(last_season_id) where last_season_id is not null;
create index if not exists season_match_awards_match_idx on public.season_match_awards(match_id);
create index if not exists season_match_awards_user_idx on public.season_match_awards(user_id);
create index if not exists season_async_awards_challenge_idx on public.season_async_awards(challenge_id);
create index if not exists season_async_awards_user_idx on public.season_async_awards(user_id);

drop policy if exists "participants can read async challenges" on public.async_challenges;
create policy "participants can read async challenges" on public.async_challenges
for select to authenticated
using ((select auth.uid()) in (challenger_user_id,challenged_user_id));

drop policy if exists "participants can read match invitations" on public.match_invitations;
create policy "participants can read match invitations" on public.match_invitations
for select to authenticated
using (
  (select auth.uid())=inviter_user_id
  or (select auth.uid())=invitee_user_id
);
