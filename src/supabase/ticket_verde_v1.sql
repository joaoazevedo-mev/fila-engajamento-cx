-- ticket_verde_v1: ticket verde preventivo de mentoria (04/12/2026)
--
-- Regra (decidida em 04/12):
--   * Único sinal verde: "conteudo_pendente" = mentoria do módulo N (N >= 1) daqui a 3 dias úteis ou menos,
--     com alguma aula de teoria do módulo N não concluída.
--   * Janela do sinal: de 3 dias úteis antes da mentoria até 1 dia útil antes (inclusive).
--   * Concluída = status 'completed' OU percentual >= 90. Teoria = aula do módulo que não é gravação nem googleMeet.
--   * Cascata: o verde só entra quando o aluno não tem nenhum motivo vermelho ou amarelo.
--   * Prazo do ticket verde: 1 dia útil antes da mentoria.
--   * Fechamento: se a janela passou e o ticket ainda está aberto (sem contato), fecha como 'preventivo_expirou'.
--     Se o aluno concluiu a teoria dentro da janela, fecha como hoje ('voltou_sem_contato').
--   * Guardrail: sem foto do progresso de hoje (lw_progresso_aula), o verde não é calculado no dia e sai um alerta.
--     Aluno sem nenhuma linha do módulo na foto não recebe verde (sem dado não é pendência).
--   * Chave: public.parametros.ticket_verde_ativo, criada DESLIGADA. Desligada, a rotina é idêntica à anterior.
--
-- Desfazer: ticket_verde_v1_reverter.sql

-- 0. Backup das funções que esta migração troca (o reverter executa estas definições) -----------------------
create table if not exists cx_v1.backup_ticket_verde_v1 (funcao text primary key, def text not null, salvo_em timestamptz not null default now());
alter table cx_v1.backup_ticket_verde_v1 enable row level security;   -- sem policies: só service_role/postgres
insert into cx_v1.backup_ticket_verde_v1 (funcao, def)
select p.oid::regprocedure::text, pg_get_functiondef(p.oid)
  from pg_proc p
 where p.oid in ('cx_v1.build_fila_diaria(date)'::regprocedure,
                 'public.processar_carga(date,integer,boolean)'::regprocedure,
                 'cx_v1.checar_entradas(date)'::regprocedure)
on conflict (funcao) do nothing;

-- 1. Chave ------------------------------------------------------------------------------------------------
alter table public.parametros add column if not exists ticket_verde_ativo boolean not null default false;

-- 2. Dia útil N dias antes de uma data ----------------------------------------------------------------------
create or replace function public.dias_uteis_antes(d date, n integer)
 returns date
 language plpgsql
 stable
 set search_path to ''
as $function$
declare
  x date := d;
  contados int := 0;
begin
  if d is null then return null; end if;
  while contados < n loop
    x := x - 1;
    if public.dia_util(x) then contados := contados + 1; end if;
  end loop;
  return x;
end $function$;

-- 3. Motivo -----------------------------------------------------------------------------------------------
alter table cx_v1.seed_cx_motivos drop constraint seed_cx_motivos_cor_check;
alter table cx_v1.seed_cx_motivos add constraint seed_cx_motivos_cor_check check (cor = any (array['vermelho','amarelo','verde']));
insert into cx_v1.seed_cx_motivos (reason_code, origem, cor, gravidade, texto)
values ('conteudo_pendente', 'lw_progresso', 'verde', 10, 'teoria do módulo pendente para a próxima mentoria')
on conflict (reason_code) do nothing;

-- 4. Motivo de fechamento novo ---------------------------------------------------------------------------------
alter table public.tickets drop constraint tickets_motivo_fechamento_check;
alter table public.tickets add constraint tickets_motivo_fechamento_check
  check (motivo_fechamento = any (array['respondeu','mensagem_extra','cancelou','fora_do_escopo','ticket_indevido',
                                        'voltou_sem_contato','saiu_da_populacao','preventivo_expirou']));
alter table public.tickets drop constraint tickets_check1;
alter table public.tickets add constraint tickets_check1
  check (status = 'aberto' or contatado_em is not null
         or motivo_fechamento = any (array['cancelou','fora_do_escopo','ticket_indevido','voltou_sem_contato',
                                           'saiu_da_populacao','preventivo_expirou']));

-- 5. Fila diária: sinal verde em cascata ------------------------------------------------------------------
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
    select c2.user_id,
           count(distinct a.unidade_id)::int as teoria_total,
           count(distinct a.unidade_id) filter (where a.status = 'completed' or a.percentual >= 90)::int as teoria_feitas
      from c2
      join public.lw_progresso_aula a
        on a.data_foto = p_date and a.user_id = c2.user_id and a.turma = c2.turma_nome
       and a.modulo_n = c2.proxima_mentoria_modulo_n and not a.eh_gravacao and a.unidade_tipo <> 'googleMeet'
     where v_verde and cardinality(c2.codes_va) = 0 and c2.is_turma_ativa
       and c2.proxima_mentoria_modulo_n >= 1
       and p_date between public.dias_uteis_antes(c2.proxima_mentoria_date, 3)
                      and public.dias_uteis_antes(c2.proxima_mentoria_date, 1)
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

-- 6. Tickets: prazo do verde e fechamento quando a janela passa ---------------------------------------------
create or replace function public.processar_carga(p_snapshot date, p_linhas_esperadas integer, p_forcar boolean default false)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  par public.parametros;
  v_recebidas int; v_anterior int; v_recesso boolean;
  v_pop int; v_transf int; v_auto int; v_voltou int; v_esc int; v_abertos int := 0; v_dona int;
  v_bl_semana int; v_bl_silencio int; v_bl_ciclos int; v_comp int; v_expirou int;
  v_resumo jsonb;
  v_ts timestamptz := (p_snapshot::timestamp at time zone 'America/Sao_Paulo');
begin
  perform pg_advisory_xact_lock(hashtext('processar_carga'));
  select * into par from parametros;

  select resumo into v_resumo from cargas where snapshot_date = p_snapshot and status = 'processada';
  if found then return v_resumo || '{"ja_processada": true}'; end if;

  if exists (select 1 from cargas where status = 'processada' and snapshot_date > p_snapshot) then
    raise exception 'Já existe carga processada posterior a %; processe em ordem.', p_snapshot;
  end if;

  select count(*) into v_recebidas from sinais_diarios where snapshot_date = p_snapshot;
  select linhas_recebidas into v_anterior from cargas where status = 'processada'
   order by snapshot_date desc limit 1;

  insert into cargas (snapshot_date, linhas_esperadas, linhas_recebidas)
  values (p_snapshot, p_linhas_esperadas, v_recebidas)
  on conflict (snapshot_date) do update
     set linhas_esperadas = excluded.linhas_esperadas, linhas_recebidas = excluded.linhas_recebidas;

  if v_recebidas = 0 or v_recebidas <> p_linhas_esperadas then
    raise exception 'Carga % incompleta: % de % linhas.', p_snapshot, v_recebidas, p_linhas_esperadas;
  end if;
  if not p_forcar and v_anterior is not null
     and v_recebidas < v_anterior * (1 - par.queda_maxima_carga_pct / 100.0) then
    raise exception 'Carga % caiu de % para % alunos. Confira a origem ou rode com p_forcar => true.',
      p_snapshot, v_anterior, v_recebidas;
  end if;

  -- falta compensada: quantas faltas do dia têm gravação assistida (antes de aplicar as regras)
  select count(*) into v_comp
    from sinais_diarios s
   where s.snapshot_date = p_snapshot and 'falta_mentoria' = any(s.motivos)
     and exists (select 1 from presencas_mentoria p
                  where p.notion_mentoria_id = s.falta_mentoria_id and p.user_id = s.user_id and p.gravacao_assistida);

  perform public.aplicar_regras_falta(p_snapshot);   -- Parte D (M6)
  v_recesso := exists (select 1 from feriados where data = p_snapshot and tipo = 'recesso');

  update tickets t
     set status = 'fechado', fechado_em = v_ts, fechado_por = 'sistema',
         motivo_fechamento = 'saiu_da_populacao', ultima_carga = p_snapshot
   where t.status <> 'fechado'
     and not exists (select 1 from sinais_diarios s where s.snapshot_date = p_snapshot and s.user_id = t.user_id);
  get diagnostics v_pop = row_count;

  update tickets t set cohort = s.cohort, ultima_carga = p_snapshot
    from sinais_diarios s
   where s.snapshot_date = p_snapshot and s.user_id = t.user_id
     and t.status <> 'fechado' and t.cohort <> s.cohort;
  get diagnostics v_transf = row_count;

  -- dona = líder da turma no Notion, enquanto o ticket não fecha
  update tickets t set dona_email = tn.lider_email
    from turmas_notion tn
   where tn.turma_nome = t.cohort and t.status <> 'fechado'
     and t.dona_email is distinct from tn.lider_email;
  get diagnostics v_dona = row_count;

  -- ticket verde (ticket_verde_v1): a janela do aviso preventivo passou sem contato
  update tickets t
     set status = 'fechado', fechado_em = v_ts, fechado_por = 'sistema',
         motivo_fechamento = 'preventivo_expirou',
         sinal_ativo = false, sinal_resolvido_em = p_snapshot, ultima_carga = p_snapshot
    from sinais_diarios s
   where s.snapshot_date = p_snapshot and s.user_id = t.user_id and s.color is null
     and t.status = 'aberto' and t.cor = 'verde' and t.prazo_em < p_snapshot;
  get diagnostics v_expirou = row_count;

  update tickets t
     set status = 'fechado', fechado_em = v_ts, fechado_por = 'sistema',
         motivo_fechamento = 'voltou_sem_contato',
         sinal_ativo = false, sinal_resolvido_em = p_snapshot, ultima_carga = p_snapshot
    from sinais_diarios s
   where par.fechar_auto_sem_contato
     and s.snapshot_date = p_snapshot and s.user_id = t.user_id and s.color is null
     and t.status = 'aberto';
  get diagnostics v_auto = row_count;

  -- verde contatado cuja janela passou: o sinal sumiu porque a mentoria chegou, não porque o aluno voltou
  update tickets t
     set sinal_ativo = false, sinal_resolvido_em = p_snapshot, ultima_carga = p_snapshot
    from sinais_diarios s
   where s.snapshot_date = p_snapshot and s.user_id = t.user_id and s.color is null
     and t.status <> 'fechado' and t.sinal_ativo
     and not (t.cor = 'verde' and t.prazo_em < p_snapshot);
  get diagnostics v_voltou = row_count;

  select count(*) into v_esc
    from tickets t join sinais_diarios s on s.snapshot_date = p_snapshot and s.user_id = t.user_id
   where t.status <> 'fechado' and rank_cor(s.color) > rank_cor(t.cor);

  update tickets t
     set motivos = s.motivos, motivos_texto = s.motivos_texto,
         sinal_ativo = true, sinal_resolvido_em = null,
         cor = case when rank_cor(s.color) > rank_cor(t.cor) then s.color else t.cor end,
         cor_alterada_em = case when rank_cor(s.color) > rank_cor(t.cor) then p_snapshot else t.cor_alterada_em end,
         prazo_em = case when rank_cor(s.color) > rank_cor(t.cor) and t.status = 'aberto'
                         then calcular_prazo(s.color, s.motivos,
                                case par.prazo_base when 'abertura' then t.aberto_em else p_snapshot end)
                         else t.prazo_em end,
         ultima_carga = p_snapshot
    from sinais_diarios s
   where s.snapshot_date = p_snapshot and s.user_id = t.user_id and s.color is not null
     and t.status <> 'fechado';

  drop table if exists _candidatos;
  create temp table _candidatos on commit drop as
  select s.*,
         exists (select 1 from silenciamentos z where z.user_id = s.user_id and z.ate >= p_snapshot) as silenciado,
         exists (select 1 from tickets t where t.user_id = s.user_id and
                  case par.limite_semanal_modo
                    when 'semana_calendario' then t.semana_abertura = date_trunc('week', p_snapshot::timestamp)::date
                    else t.aberto_em > p_snapshot - 7 end) as bloqueado_semana,
         coalesce((select bool_and(u.motivo_fechamento = 'mensagem_extra') and count(*) = par.max_ciclos_sem_resposta
                     from (select motivo_fechamento from tickets t where t.user_id = s.user_id
                            order by aberto_em desc limit par.max_ciclos_sem_resposta) u), false) as esgotou_ciclos
    from sinais_diarios s
   where s.snapshot_date = p_snapshot and s.color is not null
     and not exists (select 1 from tickets t where t.user_id = s.user_id and t.status <> 'fechado');

  select count(*) filter (where bloqueado_semana),
         count(*) filter (where silenciado and not bloqueado_semana),
         count(*) filter (where esgotou_ciclos and not silenciado and not bloqueado_semana)
    into v_bl_semana, v_bl_silencio, v_bl_ciclos
    from _candidatos;

  if public.dia_util(p_snapshot) then   -- D-2 (v2 §5)
    insert into tickets (user_id, cohort, dona_email, cor, motivos, motivos_texto, aberto_em, cor_alterada_em, prazo_em, ultima_carga)
    select c.user_id, c.cohort, tn.lider_email, c.color, c.motivos, c.motivos_texto, p_snapshot, p_snapshot,
           case when c.color = 'verde' then public.dias_uteis_antes(c.proxima_mentoria_date, 1)   -- ticket_verde_v1
                else calcular_prazo(c.color, c.motivos, p_snapshot) end,
           p_snapshot
      from _candidatos c
      left join turmas_notion tn on tn.turma_nome = c.cohort
     where not c.silenciado and not c.bloqueado_semana and not c.esgotou_ciclos;
    get diagnostics v_abertos = row_count;
  end if;

  perform public.marcar_falta_nos_tickets(p_snapshot);   -- Parte D (M6)
  v_resumo := jsonb_build_object(
    'snapshot_date', p_snapshot, 'alunos', v_recebidas, 'recesso', v_recesso, 'dia_util', public.dia_util(p_snapshot),
    'abertos', v_abertos, 'escalados', v_esc, 'transferidos', v_transf, 'dona_alterada', v_dona,
    'fechados_voltou_sem_contato', v_auto, 'marcados_aluno_voltou', v_voltou,
    'fechados_saiu_da_populacao', v_pop, 'fechados_preventivo_expirou', v_expirou,
    'bloqueados_limite_semanal', v_bl_semana, 'bloqueados_silenciados', v_bl_silencio,
    'bloqueados_ciclos_esgotados', v_bl_ciclos, 'faltas_compensadas', v_comp);

  update cargas set status = 'processada', processada_em = now(), resumo = v_resumo
   where snapshot_date = p_snapshot;
  return v_resumo;
end $function$;

-- 7. Checagem: alerta quando o verde fica suspenso no dia ---------------------------------------------------
create or replace function cx_v1.checar_entradas(p_date date default cx_v1.hoje_sp())
 returns jsonb
 language plpgsql
 stable
 set search_path to 'cx_v1'
as $function$
declare
  v_bloq text[] := '{}'; v_alert text[] := '{}';
  d text; v_hoje int; v_antes int; v_fichas int; v_casadas int; v_max date;
  v_foto date; v_comp boolean;
begin
  foreach d in array array['turmas','mentorias','fichas','lw_contact','lw_students','lw_active_days','lw_live','form_perfil'] loop
    v_hoje := null; v_antes := null;
    select linhas into v_hoje from rotina_cargas_raw where snapshot_date = p_date and tabela = d order by id desc limit 1;
    if v_hoje is null then v_bloq := v_bloq || format('%s não foi carregada hoje', d);
    elsif v_hoje = 0 and d not in ('lw_live','lw_contact','form_perfil') then v_bloq := v_bloq || format('%s veio vazia', d);
    elsif d in ('fichas','lw_students','mentorias') then
      select linhas into v_antes from rotina_cargas_raw where snapshot_date < p_date and tabela = d order by id desc limit 1;
      if v_antes is not null and v_hoje < 0.9 * v_antes then
        v_bloq := v_bloq || format('%s caiu de %s para %s linhas', d, v_antes, v_hoje);
      end if;
    end if;
  end loop;

  select count(*), count(c.user_id) into v_fichas, v_casadas
    from raw_notion_fichas f left join raw_lw_student_contact c on c.email = lower(trim(f.email))
   where f.notion_turma_id = any(cx_v1.rotina_turma_ids());
  if v_fichas = 0 or v_casadas < 0.8 * v_fichas then
    v_bloq := v_bloq || format('só %s de %s fichas casaram com aluno da LearnWorlds', v_casadas, v_fichas);
  end if;

  select count(*) into v_hoje from raw_lw_students s where s.user_id = any(cx_v1.rotina_user_ids()) and s.extracted_at::date >= p_date - 1;
  if v_hoje < 0.9 * cardinality(cx_v1.rotina_user_ids()) then
    v_bloq := v_bloq || format('só %s alunos com cadastro LearnWorlds atualizado hoje', v_hoje);
  end if;

  select max(activity_date) into v_max from raw_lw_active_days;
  if v_max is null or v_max < p_date - 1 then
    v_bloq := v_bloq || format('lake desatualizado: último dia ativo %s', v_max);
  end if;

  v_alert := v_alert || coalesce((select array_agg(distinct format('tipo de mentoria sem módulo na tabela: %s', m.tipo))
      from raw_notion_mentorias m left join seed_cx_mentoria_tipo_modulo s on s.tipo = m.tipo
     where m.notion_turma_id = any(cx_v1.rotina_turma_ids()) and s.tipo is null
       and (m.tipo like 'NCL |%' or m.tipo like 'Abertura | NCL%') and m.tipo not in ('NCL | Vida Carreira e Negócios','NCL | Plantão de Precificação','NCL | Plantão de Vendas')), '{}');
  v_alert := v_alert || coalesce((select array_agg(format('turma %s começa em %s e não está na tabela de turmas', t.turma_nome, t.inicio_date))
      from raw_notion_turmas t left join seed_cx_turma_curso_learnworlds s on s.turma_nome = t.turma_nome
     where s.turma_nome is null and t.turma_status in ('Enturmação','Aulas iniciadas') and t.inicio_date <= p_date + 30), '{}');
  v_alert := v_alert || coalesce((select array_agg(format('turma %s sem líder conhecido', t.turma_nome))
      from raw_notion_turmas t where t.notion_turma_id = any(cx_v1.rotina_turma_ids()) and t.lider_email is null), '{}');
  v_alert := v_alert || coalesce((select array_agg(format('%s fichas sem aluno na LearnWorlds', v_fichas - v_casadas)) where v_fichas > v_casadas), '{}');

  -- falta compensada: a foto do progresso por aula (n8n, 4h30) tem que ser de hoje
  select max(data_foto) into v_foto from public.lw_progresso_aula;
  v_comp := coalesce((select falta_compensada_ativa from public.parametros limit 1), false);
  if v_foto is not null and v_foto < p_date then
    v_alert := v_alert || format('progresso de aulas da LearnWorlds desatualizado: última foto %s', v_foto);
  elsif v_foto is null and v_comp then
    v_alert := v_alert || 'falta compensada ligada, mas o progresso de aulas da LearnWorlds está vazio'::text;
  end if;

  -- ticket verde (ticket_verde_v1): sem foto de hoje, o verde não é calculado no dia
  if coalesce((select ticket_verde_ativo from public.parametros limit 1), false)
     and (v_foto is null or v_foto < p_date) then
    v_alert := v_alert || 'ticket verde suspenso hoje: sem foto do progresso de aulas de hoje'::text;
  end if;

  return jsonb_build_object('ok', cardinality(v_bloq) = 0, 'bloqueios', to_jsonb(v_bloq), 'alertas', to_jsonb(v_alert),
                            'fichas', v_fichas, 'fichas_casadas', v_casadas, 'ultimo_dia_ativo', v_max);
end $function$;
