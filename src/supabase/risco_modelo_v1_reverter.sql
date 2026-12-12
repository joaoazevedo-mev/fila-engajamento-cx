-- Desfaz risco_modelo_v1.sql. Apaga as notas gravadas (nenhuma outra tabela depende delas).
drop view if exists public.v_risco_modelo_paralelo;
drop table if exists public.risco_modelo_diario;
