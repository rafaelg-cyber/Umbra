-- UMBRA HUB: identidad compartida y persistencia multi-juego
-- Ejecutar una sola vez en Supabase SQL Editor.
create table if not exists public.game_progress (
  user_id uuid not null references auth.users(id) on delete cascade,
  game_id text not null,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (user_id, game_id)
);
alter table public.game_progress enable row level security;
drop policy if exists "game progress owner write" on public.game_progress;
create policy "game progress owner write" on public.game_progress
  for all to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "game progress leaderboard read" on public.game_progress;
create policy "game progress leaderboard read" on public.game_progress
  for select to authenticated using (true);

create table if not exists public.bogota_rooms (
  code text primary key,
  host_id uuid not null references auth.users(id) on delete cascade,
  mode text not null default 'brawlball',
  status text not null default 'lobby' check (status in ('lobby','playing')),
  players jsonb not null default '{}'::jsonb,
  ball_state jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.bogota_rooms enable row level security;
drop policy if exists "authenticated can read brawl rooms" on public.bogota_rooms;
create policy "authenticated can read brawl rooms" on public.bogota_rooms
  for select to authenticated using (true);
drop policy if exists "host creates brawl room" on public.bogota_rooms;
create policy "host creates brawl room" on public.bogota_rooms
  for insert to authenticated with check (auth.uid() = host_id);
drop policy if exists "room members update brawl room" on public.bogota_rooms;
create policy "room members update brawl room" on public.bogota_rooms
  for update to authenticated using (auth.uid() = host_id or players ? auth.uid()::text)
  with check (auth.uid() = host_id or players ? auth.uid()::text);
drop policy if exists "host deletes brawl room" on public.bogota_rooms;
create policy "host deletes brawl room" on public.bogota_rooms
  for delete to authenticated using (auth.uid() = host_id);

create or replace function public.join_bogota_room(p_code text, p_player jsonb)
returns public.bogota_rooms
language plpgsql security definer set search_path = public
as $$
declare r public.bogota_rooms;
begin
  if auth.uid() is null then raise exception 'Debes iniciar sesión'; end if;
  select * into r from public.bogota_rooms where code = upper(trim(p_code)) for update;
  if not found then raise exception 'Sala no encontrada'; end if;
  if r.status <> 'lobby' then raise exception 'La partida ya comenzó'; end if;
  if jsonb_object_length(r.players) >= 8 and not (r.players ? auth.uid()::text) then raise exception 'Sala llena'; end if;
  r.players := jsonb_set(r.players, array[auth.uid()::text], p_player || jsonb_build_object('uid', auth.uid()), true);
  update public.bogota_rooms set players = r.players, updated_at = now() where code = r.code returning * into r;
  return r;
end $$;
grant execute on function public.join_bogota_room(text,jsonb) to authenticated;

create index if not exists game_progress_game_updated_idx on public.game_progress(game_id, updated_at desc);
create index if not exists bogota_rooms_created_idx on public.bogota_rooms(created_at desc);
do $$ begin
  alter publication supabase_realtime add table public.bogota_rooms;
exception when duplicate_object then null;
when undefined_object then null;
end $$;

-- Actualización atómica de la posición/acción de cada jugador: evita que dos clientes
-- se sobrescriban entre sí al enviar movimiento en tiempo real.
create or replace function public.update_bogota_player(p_code text, p_patch jsonb, p_ball_state jsonb default null)
returns void
language plpgsql security definer set search_path = public
as $$
declare r public.bogota_rooms;
begin
  if auth.uid() is null then raise exception 'Debes iniciar sesión'; end if;
  select * into r from public.bogota_rooms where code = upper(trim(p_code)) for update;
  if not found then raise exception 'Sala no encontrada'; end if;
  if not (r.players ? auth.uid()::text) then raise exception 'No perteneces a esta sala'; end if;
  update public.bogota_rooms
    set players = jsonb_set(players, array[auth.uid()::text],
          coalesce(players->auth.uid()::text,'{}'::jsonb) || coalesce(p_patch,'{}'::jsonb), true),
        ball_state = case when host_id = auth.uid() and p_ball_state is not null then p_ball_state else ball_state end,
        updated_at = now()
    where code = r.code;
end $$;
grant execute on function public.update_bogota_player(text,jsonb,jsonb) to authenticated;

create or replace function public.leave_bogota_room(p_code text)
returns void
language plpgsql security definer set search_path = public
as $$
declare r public.bogota_rooms;
begin
  if auth.uid() is null then raise exception 'Debes iniciar sesión'; end if;
  select * into r from public.bogota_rooms where code = upper(trim(p_code)) for update;
  if not found then return; end if;
  if r.host_id = auth.uid() then
    delete from public.bogota_rooms where code = r.code;
  else
    update public.bogota_rooms
      set players = players - auth.uid()::text, updated_at = now()
      where code = r.code;
  end if;
end $$;
grant execute on function public.leave_bogota_room(text) to authenticated;
