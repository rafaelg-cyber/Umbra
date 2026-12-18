-- Flick Race: skins persistentes y lobby global compartido de Umbra Hub
create table if not exists public.flick_race_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Jugador' check (char_length(display_name) between 1 and 18),
  skin_data text not null,
  updated_at timestamptz not null default now()
);
create table if not exists public.flick_race_presence (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Jugador' check (char_length(display_name) between 1 and 18),
  x double precision not null default 180,
  y double precision not null default 340,
  updated_at timestamptz not null default now()
);
alter table public.flick_race_profiles enable row level security;
alter table public.flick_race_presence enable row level security;
drop policy if exists "Flick Race profiles readable by signed-in players" on public.flick_race_profiles;
create policy "Flick Race profiles readable by signed-in players" on public.flick_race_profiles for select to authenticated using (true);
drop policy if exists "Flick Race players insert own profile" on public.flick_race_profiles;
create policy "Flick Race players insert own profile" on public.flick_race_profiles for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "Flick Race players update own profile" on public.flick_race_profiles;
create policy "Flick Race players update own profile" on public.flick_race_profiles for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "Flick Race lobby visible to signed-in players" on public.flick_race_presence;
create policy "Flick Race lobby visible to signed-in players" on public.flick_race_presence for select to authenticated using (true);
drop policy if exists "Flick Race players join as themselves" on public.flick_race_presence;
create policy "Flick Race players join as themselves" on public.flick_race_presence for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "Flick Race players move themselves" on public.flick_race_presence;
create policy "Flick Race players move themselves" on public.flick_race_presence for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "Flick Race players leave themselves" on public.flick_race_presence;
create policy "Flick Race players leave themselves" on public.flick_race_presence for delete to authenticated using (auth.uid() = user_id);
do $
begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='flick_race_presence') then
    alter publication supabase_realtime add table public.flick_race_presence;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='flick_race_profiles') then
    alter publication supabase_realtime add table public.flick_race_profiles;
  end if;
end $;
