-- ARENA BRAWL: salas online independientes para jugadores reales.
-- Ejecuta este archivo completo en Supabase SQL Editor.
create table if not exists public.arena_brawl_rooms(
 code text primary key,
 host_id uuid not null references auth.users(id) on delete cascade,
 mode text not null default 'brawlball',
 status text not null default 'lobby' check(status in('lobby','playing')),
 players jsonb not null default '{}'::jsonb,
 ball_state jsonb,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
alter table public.arena_brawl_rooms enable row level security;
drop policy if exists "arena brawl authenticated read" on public.arena_brawl_rooms;
create policy "arena brawl authenticated read" on public.arena_brawl_rooms for select to authenticated using(true);
drop policy if exists "arena brawl host creates" on public.arena_brawl_rooms;
create policy "arena brawl host creates" on public.arena_brawl_rooms for insert to authenticated with check(auth.uid()=host_id and players ? auth.uid()::text and players = jsonb_build_object(auth.uid()::text, players->(auth.uid()::text)));
drop policy if exists "arena brawl members update" on public.arena_brawl_rooms;
create policy "arena brawl members update" on public.arena_brawl_rooms for update to authenticated using(auth.uid()=host_id or players ? auth.uid()::text) with check(auth.uid()=host_id or players ? auth.uid()::text);
drop policy if exists "arena brawl host deletes" on public.arena_brawl_rooms;
create policy "arena brawl host deletes" on public.arena_brawl_rooms for delete to authenticated using(auth.uid()=host_id);

create or replace function public.join_arena_brawl_room(p_code text,p_player jsonb)
returns public.arena_brawl_rooms language plpgsql security definer set search_path=public as $$
declare r public.arena_brawl_rooms; uid text:=auth.uid()::text; player_count integer;
begin
 if auth.uid() is null then raise exception 'Debes iniciar sesión'; end if;
 select * into r from public.arena_brawl_rooms where code=upper(trim(p_code)) for update;
 if not found then raise exception 'Sala no encontrada'; end if;
 if r.status<>'lobby' then raise exception 'La partida ya comenzó'; end if;
 select count(*) into player_count from jsonb_object_keys(coalesce(r.players,'{}'::jsonb));
 if ((r.mode='duels' and player_count >= 2) or (r.mode<>'duels' and player_count >= 8)) and not (r.players ? uid) then
  raise exception 'Sala llena';
 end if;
 r.players:=jsonb_set(r.players,array[uid],coalesce(p_player,'{}'::jsonb)||jsonb_build_object('uid',uid,'team',case when mod(player_count,2)=0 then 'blue' else 'red' end),true);
 update public.arena_brawl_rooms set players=r.players,updated_at=now() where code=r.code returning * into r;
 return r;
end $$;
revoke all on function public.join_arena_brawl_room(text,jsonb) from public;
grant execute on function public.join_arena_brawl_room(text,jsonb) to authenticated;

create or replace function public.update_arena_brawl_room(p_code text,p_patch jsonb,p_ball_state jsonb default null)
returns void language plpgsql security definer set search_path=public as $$
declare r public.arena_brawl_rooms; uid text:=auth.uid()::text; k text; v jsonb; player_changes jsonb;
begin
 if auth.uid() is null then raise exception 'Debes iniciar sesión'; end if;
 select * into r from public.arena_brawl_rooms where code=upper(trim(p_code)) for update;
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
  if not (player_changes ? uid) and player_changes<>'{}'::jsonb then raise exception 'No puedes modificar a otro jugador'; end if;
  if player_changes ? uid then r.players:=jsonb_set(r.players,array[uid],coalesce(r.players->uid,'{}'::jsonb)||(player_changes->uid),true); end if;
 end if;
 if p_ball_state is not null and r.host_id=auth.uid() then r.ball_state:=p_ball_state; end if;
 update public.arena_brawl_rooms set players=r.players,mode=r.mode,status=r.status,ball_state=r.ball_state,updated_at=now() where code=r.code;
end $$;
revoke all on function public.update_arena_brawl_room(text,jsonb,jsonb) from public;
grant execute on function public.update_arena_brawl_room(text,jsonb,jsonb) to authenticated;

create or replace function public.leave_arena_brawl_room(p_code text)
returns void language plpgsql security definer set search_path=public as $$
declare r public.arena_brawl_rooms; uid text:=auth.uid()::text;
begin
 if auth.uid() is null then raise exception 'Debes iniciar sesión'; end if;
 select * into r from public.arena_brawl_rooms where code=upper(trim(p_code)) for update;
 if not found then return; end if;
 if r.host_id=auth.uid() then delete from public.arena_brawl_rooms where code=r.code;
 else update public.arena_brawl_rooms set players=players-uid,updated_at=now() where code=r.code; end if;
end $$;
revoke all on function public.leave_arena_brawl_room(text) from public;
grant execute on function public.leave_arena_brawl_room(text) to authenticated;

create index if not exists arena_brawl_rooms_created_idx on public.arena_brawl_rooms(created_at desc);
do $$ begin alter publication supabase_realtime add table public.arena_brawl_rooms;
exception when duplicate_object then null; when undefined_object then null; end $$;
