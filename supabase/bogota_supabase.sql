-- Bogotá Brawl: guardado persistente y salas en tiempo real para UMBRA HUB.
-- Ejecutar una sola vez en Supabase SQL Editor.
create table if not exists public.game_progress (
 user_id uuid not null references auth.users(id) on delete cascade,
 game_id text not null,
 data jsonb not null default '{}'::jsonb,
 updated_at timestamptz not null default now(),
 primary key(user_id,game_id)
);
alter table public.game_progress enable row level security;
drop policy if exists "game progress owner write" on public.game_progress;
create policy "game progress owner write" on public.game_progress for all to authenticated using(auth.uid()=user_id) with check(auth.uid()=user_id);
drop policy if exists "game progress leaderboard read" on public.game_progress;
create policy "game progress leaderboard read" on public.game_progress for select to authenticated using(true);
create table if not exists public.bogota_rooms(
 code text primary key,host_id uuid not null references auth.users(id) on delete cascade,
 mode text not null default 'brawlball',status text not null default 'lobby' check(status in('lobby','playing')),
 players jsonb not null default '{}'::jsonb,ball_state jsonb,created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
alter table public.bogota_rooms enable row level security;
drop policy if exists "authenticated can read brawl rooms" on public.bogota_rooms;
create policy "authenticated can read brawl rooms" on public.bogota_rooms for select to authenticated using(true);
drop policy if exists "host creates brawl room" on public.bogota_rooms;
create policy "host creates brawl room" on public.bogota_rooms for insert to authenticated with check(auth.uid()=host_id);
drop policy if exists "room members update brawl room" on public.bogota_rooms;
create policy "room members update brawl room" on public.bogota_rooms for update to authenticated using(auth.uid()=host_id or players ? auth.uid()::text) with check(auth.uid()=host_id or players ? auth.uid()::text);
drop policy if exists "host deletes brawl room" on public.bogota_rooms;
create policy "host deletes brawl room" on public.bogota_rooms for delete to authenticated using(auth.uid()=host_id);
create or replace function public.join_bogota_room(p_code text,p_player jsonb)
returns public.bogota_rooms language plpgsql security definer set search_path=public as $$
declare r public.bogota_rooms; uid text:=auth.uid()::text; player_count integer;
begin
 if auth.uid() is null then raise exception 'Debes iniciar sesión'; end if;
 select * into r from public.bogota_rooms where code=upper(trim(p_code)) for update;
 if not found then raise exception 'Sala no encontrada'; end if;
 if r.status<>'lobby' then raise exception 'La partida ya comenzó'; end if;
 select count(*) into player_count from jsonb_object_keys(coalesce(r.players,'{}'::jsonb));
 if player_count >= case when r.mode='duels' then 2 when r.mode in('knockout','brawlball','gemgrab','hotzone') then 6 else 8 end and not(r.players ? uid) then raise exception 'Sala llena'; end if;
 r.players:=jsonb_set(r.players,array[uid],coalesce(p_player,'{}'::jsonb)||jsonb_build_object('uid',uid,'team',case when mod(player_count,2)=0 then 'blue' else 'red' end),true);
 update public.bogota_rooms set players=r.players,updated_at=now() where code=r.code returning * into r;
 return r;
end $$;
revoke all on function public.join_bogota_room(text,jsonb) from public;
grant execute on function public.join_bogota_room(text,jsonb) to authenticated;
create or replace function public.update_bogota_room(p_code text,p_patch jsonb,p_ball_state jsonb default null)
returns void language plpgsql security definer set search_path=public as $$
declare r public.bogota_rooms; uid text:=auth.uid()::text; k text; v jsonb; player_changes jsonb;
begin
 if auth.uid() is null then raise exception 'Debes iniciar sesión'; end if;
 select * into r from public.bogota_rooms where code=upper(trim(p_code)) for update;
 if not found then raise exception 'Sala no encontrada'; end if;
 if not(r.players ? uid) then raise exception 'No perteneces a esta sala'; end if;
 player_changes:=coalesce(p_patch->'players','{}'::jsonb);
 if r.host_id=auth.uid() then
  for k,v in select key,value from jsonb_each(player_changes) loop
   r.players:=jsonb_set(r.players,array[k],coalesce(r.players->k,'{}'::jsonb)||v,true);
  end loop;
  if p_patch ? 'mode' then r.mode:=p_patch->>'mode'; end if;
  if p_patch ? 'status' then
   if p_patch->>'status' not in('lobby','playing') then raise exception 'Estado inválido'; end if;
   r.status:=p_patch->>'status';
  end if;
 else
  if p_patch ? 'mode' or p_patch ? 'status' then raise exception 'Solo el anfitrión puede cambiar la sala'; end if;
  if player_changes ? uid is false and player_changes<>'{}'::jsonb then raise exception 'No puedes modificar a otro jugador'; end if;
  if player_changes ? uid then r.players:=jsonb_set(r.players,array[uid],coalesce(r.players->uid,'{}'::jsonb)||(player_changes->uid),true); end if;
 end if;
 if p_ball_state is not null and r.host_id=auth.uid() then r.ball_state:=p_ball_state; end if;
 update public.bogota_rooms set players=r.players,mode=r.mode,status=r.status,ball_state=r.ball_state,updated_at=now() where code=r.code;
end $$;
revoke all on function public.update_bogota_room(text,jsonb,jsonb) from public;
grant execute on function public.update_bogota_room(text,jsonb,jsonb) to authenticated;
create or replace function public.leave_bogota_room(p_code text)
returns void language plpgsql security definer set search_path=public as $$
declare r public.bogota_rooms; uid text:=auth.uid()::text;
begin
 if auth.uid() is null then raise exception 'Debes iniciar sesión'; end if;
 select * into r from public.bogota_rooms where code=upper(trim(p_code)) for update;
 if not found then return; end if;
 if r.host_id=auth.uid() then delete from public.bogota_rooms where code=r.code;
 else update public.bogota_rooms set players=players-uid,updated_at=now() where code=r.code; end if;
end $$;
revoke all on function public.leave_bogota_room(text) from public;
grant execute on function public.leave_bogota_room(text) to authenticated;
create index if not exists bogota_rooms_created_idx on public.bogota_rooms(created_at desc);
do $$ begin alter publication supabase_realtime add table public.bogota_rooms;
exception when duplicate_object then null; when undefined_object then null; end $$;
