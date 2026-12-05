-- UMBRA: sistema de desafíos y sincronización de duelos 1 contra 1
-- Ejecutar completo en Supabase > SQL Editor.

create table if not exists public.duel_challenges (
  id uuid primary key default gen_random_uuid(),
  challenger_id uuid not null references auth.users(id) on delete cascade,
  opponent_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending','accepted','rejected','cancelled','finished')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint duel_not_self check (challenger_id <> opponent_id)
);

create index if not exists duel_challenges_incoming_idx
  on public.duel_challenges (opponent_id, status, created_at desc);
create index if not exists duel_challenges_outgoing_idx
  on public.duel_challenges (challenger_id, status, created_at desc);

create table if not exists public.duel_states (
  duel_id uuid not null references public.duel_challenges(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  x double precision not null default 0.18 check (x >= 0 and x <= 1),
  y double precision not null default 0.5 check (y >= 0 and y <= 1),
  hp integer not null default 5 check (hp >= 0 and hp <= 5),
  face double precision not null default 0,
  attack_seq integer not null default 0,
  updated_at timestamptz not null default now(),
  primary key (duel_id, user_id)
);

alter table public.duel_challenges enable row level security;
alter table public.duel_states enable row level security;

drop policy if exists "duel participants read challenges" on public.duel_challenges;
create policy "duel participants read challenges"
on public.duel_challenges for select to authenticated
using (auth.uid() = challenger_id or auth.uid() = opponent_id);

drop policy if exists "players create own challenges" on public.duel_challenges;
create policy "players create own challenges"
on public.duel_challenges for insert to authenticated
with check (auth.uid() = challenger_id and challenger_id <> opponent_id and status = 'pending');

drop policy if exists "participants update challenges" on public.duel_challenges;
create policy "participants update challenges"
on public.duel_challenges for update to authenticated
using (auth.uid() = challenger_id or auth.uid() = opponent_id)
with check (auth.uid() = challenger_id or auth.uid() = opponent_id);

drop policy if exists "duel participants read states" on public.duel_states;
create policy "duel participants read states"
on public.duel_states for select to authenticated
using (
  exists (
    select 1 from public.duel_challenges d
    where d.id = duel_id
      and (auth.uid() = d.challenger_id or auth.uid() = d.opponent_id)
  )
);

drop policy if exists "players write own duel state" on public.duel_states;
create policy "players write own duel state"
on public.duel_states for insert to authenticated
with check (
  auth.uid() = user_id and exists (
    select 1 from public.duel_challenges d
    where d.id = duel_id and d.status = 'accepted'
      and (auth.uid() = d.challenger_id or auth.uid() = d.opponent_id)
  )
);

drop policy if exists "players update own duel state" on public.duel_states;
create policy "players update own duel state"
on public.duel_states for update to authenticated
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

grant select, insert, update on public.duel_challenges to authenticated;
grant select, insert, update on public.duel_states to authenticated;
