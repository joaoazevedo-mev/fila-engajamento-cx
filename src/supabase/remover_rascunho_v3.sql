-- remover_rascunho_v3: remove do banco a entrada e as checagens do rascunho da v3.2 (10/12/2026)
--
-- Por quê: desde 03/12 (ADR 0006) o rascunho v4 monta o plano no n8n (planejador.js) e confere o texto
-- no n8n (guardrails.js, que já tem as 12 regras da checar_rascunho). Nenhuma função, view ou workflow
-- do repositório usa estes objetos, e todos os rascunhos desde 03/12 são voz_v4+regras_v1.
--
-- Remove:
--   * public.v_rascunho_entrada            (view, só service_role)
--   * public.checar_rascunho(text)          (atalho sem a regra 12)
--   * public.checar_rascunho(text, text)    (12 regras)
--
-- Não afeta: app, rotina diária, n8n v4, evals (gerar_v3.py usa a cópia em src/supabase/checar_rascunho.sql).
-- Efeito colateral: voltar o n8n para a v3.2 passa a exigir rodar o reverter antes.
--
-- Aplicada em produção em 10/12/2026 (migração remover_rascunho_v3).
-- Desfazer: remover_rascunho_v3_reverter.sql (recria os três objetos, com grants e comentários, a partir do backup).

-- 0. Backup das definições, na ordem em que o reverter precisa recriar ---------------------------------------
create table if not exists cx_v1.backup_remover_rascunho_v3 (
  ordem int primary key, objeto text not null, def text not null, salvo_em timestamptz not null default now());
alter table cx_v1.backup_remover_rascunho_v3 enable row level security;   -- sem policies: só service_role/postgres

insert into cx_v1.backup_remover_rascunho_v3 (ordem, objeto, def)
select * from (values
  -- a versão com entrada primeiro: o atalho (language sql) chama ela e é validado na criação
  (1, 'public.checar_rascunho(text,text)', pg_get_functiondef('public.checar_rascunho(text,text)'::regprocedure)),
  (2, 'public.checar_rascunho(text)',      pg_get_functiondef('public.checar_rascunho(text)'::regprocedure)),
  (3, 'grants checar_rascunho',
      'revoke all on function public.checar_rascunho(text, text) from public, anon, authenticated;'
   || ' grant execute on function public.checar_rascunho(text, text) to service_role;'
   || ' revoke all on function public.checar_rascunho(text) from public, anon, authenticated;'
   || ' grant execute on function public.checar_rascunho(text) to service_role;'),
  (4, 'comentarios checar_rascunho',
      format('comment on function public.checar_rascunho(text, text) is %L;',
             obj_description('public.checar_rascunho(text,text)'::regprocedure, 'pg_proc'))
   || format(' comment on function public.checar_rascunho(text) is %L;',
             obj_description('public.checar_rascunho(text)'::regprocedure, 'pg_proc'))),
  (5, 'public.v_rascunho_entrada',
      'create view public.v_rascunho_entrada with (security_invoker = true) as '
   || pg_get_viewdef('public.v_rascunho_entrada'::regclass, true)),
  (6, 'grants v_rascunho_entrada',
      'revoke all on public.v_rascunho_entrada from anon, authenticated;'
   || ' grant all on public.v_rascunho_entrada to service_role;'),
  (7, 'comentario v_rascunho_entrada',
      format('comment on view public.v_rascunho_entrada is %L;',
             obj_description('public.v_rascunho_entrada'::regclass, 'pg_class')))
) v(ordem, objeto, def)
on conflict (ordem) do nothing;

-- 1. Remoção (sem cascade: se algo novo depender destes objetos, a migração falha e nada é removido) -----
drop view public.v_rascunho_entrada;
drop function public.checar_rascunho(text);
drop function public.checar_rascunho(text, text);
