create table if not exists private.tournaments (
 id uuid primary key default gen_random_uuid(), tournament_key text not null unique,
 title_fa text not null, description_fa text not null default '',
 capacity integer not null check(capacity in (8,16,32)),
 status text not null default 'registration' check(status in ('registration','in_progress','finished','cancelled')),
 registration_ends_at timestamptz not null, prize_coins bigint not null default 3000 check(prize_coins>=0),
 prize_gems bigint not null default 3 check(prize_gems>=0), finalist_coins bigint not null default 1500 check(finalist_coins>=0),
 champion_user_id uuid references auth.users(id), runner_up_user_id uuid references auth.users(id), created_at timestamptz not null default now()
);
create table if not exists private.tournament_entries (
 tournament_id uuid not null references private.tournaments(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 seed integer, joined_at timestamptz not null default now(), eliminated_round integer,
 primary key(tournament_id,user_id)
);
create table if not exists private.tournament_bracket_matches (
 id uuid primary key default gen_random_uuid(), tournament_id uuid not null references private.tournaments(id) on delete cascade,
 round_number integer not null, match_number integer not null,
 player_one_id uuid references auth.users(id), player_two_id uuid references auth.users(id),
 match_id uuid unique references public.matches(id), winner_user_id uuid references auth.users(id),
 status text not null default 'pending' check(status in ('pending','waiting','in_progress','completed')),
 created_at timestamptz not null default now(), unique(tournament_id,round_number,match_number)
);
alter table private.tournaments enable row level security;
alter table private.tournament_entries enable row level security;
alter table private.tournament_bracket_matches enable row level security;
revoke all on private.tournaments,private.tournament_entries,private.tournament_bracket_matches from public,anon,authenticated;
insert into private.tournaments(tournament_key,title_fa,description_fa,capacity,status,registration_ends_at,prize_coins,prize_gems,finalist_coins)
values
 ('arena_knockout_opening_8','جام حذفی ۸ نفره','سه مرحله رقابت حذفی برای فتح جام آرنا.',8,'registration',now()+interval '7 days',3000,3,1500),
 ('arena_knockout_16','جام حذفی ۱۶ نفره','چهار مرحله رقابت حذفی برای قهرمانی آرنا.',16,'registration',now()+interval '7 days',6000,6,3000),
 ('arena_knockout_32','جام بزرگ ۳۲ نفره','پنج مرحله رقابت حذفی؛ مسیر طولانی تا قهرمانی.',32,'registration',now()+interval '7 days',12000,12,6000)
on conflict(tournament_key) do nothing;
