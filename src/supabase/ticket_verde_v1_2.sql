-- ticket_verde_v1_2: a teoria do módulo conta só vídeo (06/12/2026)
--
-- PDF e e-book (pbEbook) saem da contagem do ticket verde. Pendente = vídeo do módulo, que não é gravação,
-- não concluído (concluído = 'completed' ou percentual >= 90). Cascata, janela, prazo e recesso não mudam.
-- O planejador do rascunho usa o mesmo filtro (REGRAS.TEORIA_UNIDADE_TIPO).
-- Depende de ticket_verde_v1_1. Desfazer: ticket_verde_v1_2_reverter.sql

create table if not exists cx_v1.backup_ticket_verde_v1_2 (funcao text primary key, def text not null, salvo_em timestamptz not null default now());
alter table cx_v1.backup_ticket_verde_v1_2 enable row level security;   -- sem policies: só service_role/postgres
insert into cx_v1.backup_ticket_verde_v1_2 (funcao, def)
select p.oid::regprocedure::text, pg_get_functiondef(p.oid)
  from pg_proc p where p.oid = 'cx_v1.build_fila_diaria(date)'::regprocedure
on conflict (funcao) do nothing;

create or replace function cx_v1.build_fila_diaria(p_date date)
 returns integer
 language plpgsql
 set search_path to 'cx_v1'
as $function$
declare
  n int;
  v_espera int := (select valor from seed_cx_parametros where chave = 'risco_entrada_espera_dias');
  -- (b) recomeço da contagem depois do recesso; só vale quando não há recesso hoje nem nos próximos 3 dias
  v_pos_recesso date := case
    when not exists (select 1 from public.feriados f where f.tipo = 'recesso' and f.data between p_date and p_date + 3)
    then (select max(f.data) + 1 from public.feriados f where f.tipo = 'recesso' and f.data < p_date) end;
  -- ticket verde: só com a chave ligada E com a foto do progresso de hoje (guardrail contra falso positivo)
  v_verde boolean := coalesce((select par.ticket_verde_ativo from public.parametros par limit 1), false)
                     and exists (select 1 from public.lw_progresso_aula a where a.data_foto = p_date);
begin
  delete from mart_cx_fila_diaria where snapshot_date = p_date;
  insert into mart_cx_fila_diaria
    (snapshot_date, user_id, cohort, notion_ficha_id, notion_turma_id, turma_nome, lider_email, status_formacao,
     color_final, reason_codes, reasons, has_signal, last_active_date, days_without_activity, onboarding_stage,
     ultima_mentoria_date, ultima_mentoria_tipo, proxima_mentoria_date, proxima_mentoria_tipo, proxima_mentoria_modulo_n,
     espera_ate_1a_aula_dias, ultima_mentoria_id)
  with nt as (select * from mart_cx_student_signals_daily_notion where snapshot_date = p_date and is_turma_atual and is_na_fila),
  sd as (select * from mart_cx_student_signals_daily where snapshot_date = p_date),
  b as (
    select nt.*, sd.cohort, sd.last_active_date, sd.onboarding_stage, sd.sig_onboarding_stuck,
           t.inicio_date,
           fi.onboarding_status as ficha_onboarding,
           coalesce(p_date >= t.inicio_date, false) as turma_comecou,
           p_date - greatest(coalesce(sd.last_active_date, p_date - sd.days_without_activity), t.inicio_date, v_pos_recesso) as dias_sem_estudar,
           t.inicio_date - least(fi.primeira_matricula, (ls.created_at at time zone 'America/Sao_Paulo')::date) as espera
      from nt
      left join sd using (user_id)
      left join raw_notion_turmas t on t.notion_turma_id = nt.notion_turma_id
      left join raw_notion_fichas fi on fi.notion_ficha_id = nt.notion_ficha_id
      left join raw_lw_students ls on ls.user_id = nt.user_id
  ), c1 as (
    select b.*,
      array_remove(array[
        case when turma_comecou and dias_sem_estudar >= 30 then 'inativo_30d' end,
        case when sig_onboarding_stuck then 'onboarding_travado' end,                 -- desde a criação da conta
        case when ficha_onboarding = 'No show' then 'falta_onboarding' end,          -- (a)
        case when turma_comecou and dias_sem_estudar between 14 and 29 then 'inativo_14d' end], null)
      || case when sig_missed_mentoria then array['faltou_mentoria'] else '{}'::text[] end as codes0
      from b
  ), c2 as (
    select c1.*, case when cardinality(codes0) > 0 and espera >= v_espera
                      then codes0 || array['risco_entrada'] else codes0 end as codes_va
      from c1
  ), tp as (
    -- teoria do módulo da próxima mentoria (ticket_verde_v1): só para quem não tem vermelho nem amarelo (cascata)
    -- teoria = vídeo que não é gravação; PDF, e-book (pbEbook), live e questionário não contam (ticket_verde_v1_2)
    select c2.user_id,
           count(distinct a.unidade_id)::int as teoria_total,
           count(distinct a.unidade_id) filter (where a.status = 'completed' or a.percentual >= 90)::int as teoria_feitas
      from c2
      join public.lw_progresso_aula a
        on a.data_foto = p_date and a.user_id = c2.user_id and a.turma = c2.turma_nome
       and a.modulo_n = c2.proxima_mentoria_modulo_n and not a.eh_gravacao and a.unidade_tipo = 'video'   -- ticket_verde_v1_2: só vídeo
     where v_verde and cardinality(c2.codes_va) = 0 and c2.is_turma_ativa
       and c2.proxima_mentoria_modulo_n >= 1
       and p_date between public.dias_uteis_antes(c2.proxima_mentoria_date, 3)
                      and public.dias_uteis_antes(c2.proxima_mentoria_date, 1)
       -- ticket_verde_v1_1: não abre verde se houver recesso entre hoje e a mentoria
       and not exists (select 1 from public.feriados fr
                        where fr.tipo = 'recesso' and fr.data between p_date and c2.proxima_mentoria_date)
     group by c2.user_id
  ), c3 as (
    select c2.*, tp.teoria_total, tp.teoria_feitas,
           case when tp.teoria_total > 0 and tp.teoria_feitas < tp.teoria_total
                then c2.codes_va || array['conteudo_pendente'] else c2.codes_va end as codes
      from c2 left join tp using (user_id)
  ), c as (
    select c3.*,
      (select array_agg(m.reason_code order by m.gravidade) from seed_cx_motivos m where m.reason_code = any(c3.codes)) ord,
      (select count(*) from seed_cx_motivos m where m.reason_code = any(c3.codes) and m.cor = 'vermelho') n_v,
      (select count(*) from seed_cx_motivos m where m.reason_code = any(c3.codes) and m.cor = 'amarelo') n_a,
      (select count(*) from seed_cx_motivos m where m.reason_code = any(c3.codes) and m.cor = 'verde') n_g
      from c3
  )
  select p_date, user_id, cohort, notion_ficha_id, notion_turma_id, turma_nome, lider_email, status_formacao,
         case when n_v > 0 or n_a >= 2 then 'vermelho' when n_a = 1 then 'amarelo' when n_g > 0 then 'verde' end,
         coalesce(ord, '{}'),
         (select string_agg(case m.reason_code
                   when 'faltou_mentoria' then 'faltou à mentoria de ' || to_char(c.ultima_mentoria_date, 'DD/MM')
                        || ' (' || replace(replace(c.ultima_mentoria_tipo, 'NCL | ', ''), ' | NCL', '') || ')'
                   when 'inativo_14d' then 'sem estudar há ' || c.dias_sem_estudar || ' dias'
                   when 'inativo_30d' then 'sem estudar há ' || c.dias_sem_estudar || ' dias'
                   when 'risco_entrada' then 'risco de entrada: esperou ' || c.espera || ' dias até a 1ª aula'
                   when 'conteudo_pendente' then (c.teoria_total - c.teoria_feitas) || ' de ' || c.teoria_total
                        || ' aulas do Módulo ' || c.proxima_mentoria_modulo_n || ' pendentes para a mentoria de '
                        || to_char(c.proxima_mentoria_date, 'DD/MM')
                   else m.texto end, '; ' order by m.gravidade)
            from seed_cx_motivos m where m.reason_code = any(c.codes)),
         n_v > 0 or n_a > 0 or n_g > 0,
         last_active_date, dias_sem_estudar, onboarding_stage,
         ultima_mentoria_date, ultima_mentoria_tipo, proxima_mentoria_date, proxima_mentoria_tipo, proxima_mentoria_modulo_n,
         espera, ultima_mentoria_id
    from c;
  get diagnostics n = row_count;
  return n;
end $function$;
