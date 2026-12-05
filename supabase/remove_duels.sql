-- UMBRA 2.0: elimina las tablas que pertenecían al sistema de duelos.
-- Ejecuta este archivo en Supabase > SQL Editor solo si ya habías creado esas tablas.
drop table if exists public.duel_states;
drop table if exists public.duel_challenges;
