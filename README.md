# Quiz Arena

A Persian-first online quiz battle game for Android, built with Flutter and Flame, backed by Supabase.

## Product direction

- Real-time and asynchronous matches
- Duel and Battle modes
- Persian question bank and categories
- Profiles, XP, friends, private messaging, seasonal leagues, rankings, daily and weekly missions, achievements and login streak rewards
- Server-authoritative scoring and wallet operations
- Bazaar-compatible purchases verified on the backend

## Technology

- Flutter / Dart
- Flame for 2D game scenes and effects
- Riverpod for application state
- GoRouter for navigation
- Supabase Auth, PostgreSQL, Realtime, Storage and Edge Functions
- GitHub Actions for quality checks and Android builds

## Repository layout

```
lib/
  app/
  core/
  features/
  main.dart
supabase/
  migrations/
  functions/
test/
.github/workflows/
```

## Backend project

Supabase project ref: `oohecycozozlhgfgcaea`  
Region: `eu-central-1` (Frankfurt)

The initial database foundation has been applied to the live Supabase project in three migrations. The SQL source files are being brought under version control and must be kept aligned with the live database before any fresh environment is provisioned.

## Security principles

- Never ship the Supabase service-role key in the app.
- Do not trust client-submitted scores, answer correctness, timers, wallet balances or purchase verification.
- Keep answer keys and authoritative match state server-side.
- Use Row Level Security for user-scoped data.
- Verify all store receipts server-side and make fulfillment idempotent.

## Development

Install Flutter stable and run:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

## Supabase client configuration

The app reads the public Supabase URL and publishable key at build time. Use only the publishable key in the mobile app, never a service-role or secret key. Enable email/password sign-up in Supabase Auth. If email confirmation is enabled, configure SMTP and the confirmation redirect URL before production release.

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://oohecycozozlhgfgcaea.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

The app initializes Supabase when both values are provided. Email/password sign-up, sign-in, session restoration, sign-out and password-recovery email requests are implemented. The database trigger creates each new user's profile and empty wallet; the client does not insert either record directly. Password-reset deep-link handling and payment verification remain pending. Quick 1v1 matchmaking uses a server-managed FIFO queue. Battle Mode now supports private 3–8 player rooms, six-character join codes, ready checks, shared server-timed questions and server-calculated final rankings. Seasonal leagues award points for completed ranked matches, maintain five competitive tiers, publish server-generated leaderboards and distribute end-of-season coin rewards. The mission center tracks daily and weekly match goals, permanent achievements, async challenge completions and server-claimed daily login streak rewards. Player progression uses a server-authoritative cumulative XP curve, level-up coin milestones and a private XP history ledger.


### Ranked match integrity

Quiz Arena records server-side integrity signals for repeated ranked opponents, suspiciously consistent results, unusually fast correct answers, unanswered-question patterns, and long presence gaps. Players can report match participants after a completed game. Moderators review signals and reports in the in-app Match Integrity panel and may apply or revoke temporary ranked-only restrictions. Detection signals are not treated as automatic proof of cheating, and no automatic ban is issued.


### Appeals and disciplinary history

Players can open the **Discipline history and appeal** screen from their profile to review current and past ranked-match restrictions, their reason and expiry, and the status or decision notes for an appeal. One appeal can be submitted per restriction while it is active. The appeal includes a required explanation and optional supporting evidence.

Moderators review pending appeals in the Match Integrity panel. They can move an appeal into review, accept it, or reject it, with a recorded decision note. Accepting an appeal immediately revokes the linked ranked-only restriction. Final decisions cannot be overwritten through the appeal RPC. Casual friend matches and private group battles remain unaffected by ranked restrictions.
