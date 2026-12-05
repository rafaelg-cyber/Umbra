-- UMBRA ranking v2
-- Ejecuta este archivo una sola vez en Supabase > SQL Editor.
alter table public.player_rankings
  add column if not exists ranking_score bigint not null default 0,
  add column if not exists boss_wins integer not null default 0,
  add column if not exists difficulty_wins integer not null default 0,
  add column if not exists achievement_count integer not null default 0,
  add column if not exists minigame_runs integer not null default 0,
  add column if not exists minigame_score bigint not null default 0,
  add column if not exists gold_balance bigint not null default 0;

update public.player_rankings
set ranking_score = coalesce(ranking_score, 0),
    boss_wins = coalesce(boss_wins, total_wins, 0),
    difficulty_wins = coalesce(difficulty_wins, 0),
    achievement_count = coalesce(achievement_count, 0),
    minigame_runs = coalesce(minigame_runs, 0),
    minigame_score = coalesce(minigame_score, 0),
    gold_balance = coalesce(gold_balance, total_gold, 0);

create index if not exists player_rankings_score_idx
  on public.player_rankings (ranking_score desc, boss_wins desc, achievement_count desc);
