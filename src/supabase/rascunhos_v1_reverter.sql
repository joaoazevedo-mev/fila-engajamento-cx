-- Desfaz rascunhos_v1.sql. Nada no banco depende destes objetos.
-- ATENÇÃO: apaga os rascunhos gerados e os textos enviados guardados na tabela.

drop view if exists public.v_rascunho_entrada;
drop function if exists public.pegar_pedidos_rascunho(int);
drop function if exists public.criar_pedidos_rascunho();
drop function if exists public.registrar_envio(bigint, text);
drop function if exists public.pedir_rascunho(uuid);
drop table if exists public.rascunhos;          -- leva junto índices, trigger e policy
drop function if exists public.rascunhos_tocar();
