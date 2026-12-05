-- UMBRA: reparar el trigger que prepara los perfiles al crear una cuenta.
-- Ejecutar una sola vez en Supabase > SQL Editor > New query.
-- La creación de auth.users nunca debe fallar porque una fila social no pudo insertarse.
create or replace function public.create_player_profile()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  generated_name text;
begin
  generated_name := 'Jugador_' || left(replace(new.id::text, '-', ''), 12);

  begin
    insert into public.player_profiles (user_id, display_name)
    values (new.id, generated_name)
    on conflict (user_id) do nothing;
  exception when others then
    raise warning 'UMBRA: no se pudo crear player_profiles para %: %', new.id, sqlerrm;
  end;

  begin
    insert into public.player_rankings (user_id, total_wins, total_gold)
    values (new.id, 0, 0)
    on conflict (user_id) do nothing;
  exception when others then
    raise warning 'UMBRA: no se pudo crear player_rankings para %: %', new.id, sqlerrm;
  end;

  return new;
end;
$$;

-- Completar perfiles y rankings que hayan quedado pendientes por registros anteriores.
insert into public.player_profiles (user_id, display_name)
select u.id, 'Jugador_' || left(replace(u.id::text, '-', ''), 12)
from auth.users u
on conflict (user_id) do nothing;

insert into public.player_rankings (user_id, total_wins, total_gold)
select u.id, 0, 0
from auth.users u
on conflict (user_id) do nothing;
