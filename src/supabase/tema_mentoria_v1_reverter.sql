-- =====================================================================
-- tema_mentoria_v1_reverter
-- Volta funções, views e dados ao estado anterior a tema_mentoria_v1.
-- =====================================================================

-- 3. atualizar_presencas (versão original) ---------
CREATE OR REPLACE FUNCTION cx_v1.atualizar_presencas(p_date date)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'cx_v1', 'public'
AS $function$
declare v_jan int := (select valor::int from seed_cx_parametros where chave = 'falta_janela_presenca_dias'); n int;
        v_comp boolean := coalesce((select falta_compensada_ativa from public.parametros limit 1), false);
begin
  create temp table _pres on commit drop as
  with al as (
    select s.user_id, s.notion_turma_id, s.turma_nome, s.curso_mentorias_id
      from mart_cx_student_signals_daily_notion s
     where s.snapshot_date = p_date and s.is_turma_atual and s.curso_mentorias_id is not null
  ), mt as (
    select * from int_notion_mentoria_turma
     where not is_duplicata and conta_para_falta and coalesce(status, '') <> 'Cancelada' and mentoria_date < p_date
  )
  select al.user_id, mt.notion_mentoria_id, al.turma_nome turma, mt.mentoria_date mentoria_data,
         replace(replace(mt.tipo, 'NCL | ', ''), ' | NCL', '') tema, mt.modulo_n, mt.secao_n,
         case
           when exists (select 1 from raw_lw_live_attendance l where l.user_id = al.user_id and l.product_id = al.curso_mentorias_id
                          and l.attendance_date between mt.mentoria_date and mt.mentoria_date + v_jan and l.attendance_date <= p_date) then true
           when exists (select 1 from raw_lw_live_attendance l where l.product_id = al.curso_mentorias_id
                          and l.attendance_date between mt.mentoria_date and mt.mentoria_date + v_jan and l.attendance_date <= p_date) then false
         end presente,
         (select case when bool_or(l.activity = 'live_session_attended') then 'ao_vivo' else 'manual' end
            from raw_lw_live_attendance l where l.user_id = al.user_id and l.product_id = al.curso_mentorias_id
             and l.attendance_date between mt.mentoria_date and mt.mentoria_date + v_jan and l.attendance_date <= p_date) presenca_origem,
         p_date > mt.mentoria_date + v_jan confirmado,
         -- falta compensada: gravação daquela mentoria (mesma turma e módulo) concluída
         (v_comp and exists (select 1 from public.lw_progresso_aula g
                               where g.user_id = al.user_id and g.turma = al.turma_nome and g.modulo_n = mt.modulo_n
                                 and g.eh_gravacao and g.status = 'completed')) gravacao_assistida
    from al join mt on mt.notion_turma_id = al.notion_turma_id;

  -- mentoria cancelada ou remarcada para depois: some da turma atual do aluno
  delete from public.presencas_mentoria p
   using (select distinct user_id, turma from _pres) a
   where p.user_id = a.user_id and p.turma = a.turma
     and not exists (select 1 from _pres x where x.user_id = p.user_id and x.notion_mentoria_id = p.notion_mentoria_id);

  insert into public.presencas_mentoria (user_id, notion_mentoria_id, turma, mentoria_data, tema, modulo_n, secao_n,
                                         presente, presenca_origem, confirmado, gravacao_assistida, atualizado_em)
  select user_id, notion_mentoria_id, turma, mentoria_data, tema, modulo_n, secao_n, presente, presenca_origem, confirmado,
         gravacao_assistida, now()
    from _pres
  on conflict (user_id, notion_mentoria_id) do update set
     turma = excluded.turma, mentoria_data = excluded.mentoria_data, tema = excluded.tema, modulo_n = excluded.modulo_n,
     secao_n = excluded.secao_n, presente = excluded.presente, presenca_origem = excluded.presenca_origem,
     confirmado = excluded.confirmado, gravacao_assistida = excluded.gravacao_assistida, atualizado_em = now();
  get diagnostics n = row_count;
  drop table _pres;
  return n;
end $function$;

-- 4. carregar_dia (versão original)
CREATE OR REPLACE FUNCTION cx_v1.carregar_dia(p_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'cx_v1', 'public'
AS $function$
declare v_build jsonb; v_n int; v_pres int;
begin
  if exists (select 1 from public.cargas where snapshot_date = p_date and status = 'processada') then
    v_build := cx_v1.build_dia(p_date);
    v_pres := cx_v1.atualizar_presencas(p_date);
    return jsonb_build_object('snapshot_date', p_date, 'ja_processada', true, 'presencas', v_pres);
  end if;
  v_build := cx_v1.build_dia(p_date);
  v_pres := cx_v1.atualizar_presencas(p_date);

  insert into public.alunos_contato (user_id, nome, email, telefone_e164, telefone_status, atualizado_em)
  select f.user_id, coalesce(nullif(c.full_name,''), fi.aluno_nome), c.email,
         (cx_v1.normalizar_telefone(fi.telefone)).e164, (cx_v1.normalizar_telefone(fi.telefone)).status, now()
    from cx_v1.mart_cx_fila_diaria f
    left join cx_v1.raw_lw_student_contact c on c.user_id = f.user_id
    left join cx_v1.raw_notion_fichas fi on fi.notion_ficha_id = f.notion_ficha_id
   where f.snapshot_date = p_date
  on conflict (user_id) do update set nome = excluded.nome, email = excluded.email,
     telefone_e164 = excluded.telefone_e164, telefone_status = excluded.telefone_status, atualizado_em = now();

  insert into public.turmas_notion (turma_nome, notion_turma_id, lider_email, inicio_date, fim_date)
  select turma_nome, notion_turma_id, lider_email, inicio_date, fim_date from cx_v1.raw_notion_turmas where turma_nome is not null
  on conflict (turma_nome) do update set notion_turma_id = excluded.notion_turma_id,
     lider_email = excluded.lider_email, inicio_date = excluded.inicio_date, fim_date = excluded.fim_date, atualizado_em = now();

  -- sinais_diarios = mart_cx_fila_diaria; faltou_mentoria (spec) → falta_mentoria (Parte C)
  insert into public.sinais_diarios (snapshot_date, user_id, cohort, last_active_date, days_inactive,
                                     onboarding_stage, color, motivos, motivos_texto, falta_mentoria_id, falta_mentoria_date,
                                     proxima_mentoria_date, proxima_mentoria_tema, proxima_mentoria_modulo)
  select snapshot_date, user_id, turma_nome, last_active_date, days_without_activity, onboarding_stage,
         color_final, array_replace(reason_codes, 'faltou_mentoria', 'falta_mentoria'), reasons,
         case when 'faltou_mentoria' = any(reason_codes) then ultima_mentoria_id end,
         case when 'faltou_mentoria' = any(reason_codes) then ultima_mentoria_date end,
         proxima_mentoria_date,
         replace(replace(proxima_mentoria_tipo, 'NCL | ', ''), ' | NCL', ''),
         proxima_mentoria_modulo_n
    from cx_v1.mart_cx_fila_diaria where snapshot_date = p_date
  on conflict (snapshot_date, user_id) do update set cohort = excluded.cohort,
     last_active_date = excluded.last_active_date, days_inactive = excluded.days_inactive,
     onboarding_stage = excluded.onboarding_stage, color = excluded.color,
     motivos = excluded.motivos, motivos_texto = excluded.motivos_texto, falta_mentoria_id = excluded.falta_mentoria_id,
     falta_mentoria_date = excluded.falta_mentoria_date, proxima_mentoria_date = excluded.proxima_mentoria_date,
     proxima_mentoria_tema = excluded.proxima_mentoria_tema, proxima_mentoria_modulo = excluded.proxima_mentoria_modulo,
     carregado_em = now();

  insert into public.alunos_perfil (user_id, respondido_em, razao_entrar, pratica_mev, barreiras, principal_barreira,
                                    apoio_desejado, objetivo_clinico_12m, objetivo_negocio_12m, atualizado_em)
  select distinct on (f.user_id) f.user_id, p.respondido_em::date, p.razao_entrar, p.pratica_mev, p.barreiras,
         p.principal_barreira, p.apoio_desejado, p.objetivo_clinico_12m, p.objetivo_negocio_12m, now()
    from cx_v1.mart_cx_fila_diaria f
    join cx_v1.raw_notion_form_perfil p on p.lw_user_id = f.user_id
   where f.snapshot_date = p_date
   order by f.user_id, p.respondido_em desc nulls last
  on conflict (user_id) do update set respondido_em = excluded.respondido_em, razao_entrar = excluded.razao_entrar,
     pratica_mev = excluded.pratica_mev, barreiras = excluded.barreiras, principal_barreira = excluded.principal_barreira,
     apoio_desejado = excluded.apoio_desejado, objetivo_clinico_12m = excluded.objetivo_clinico_12m,
     objetivo_negocio_12m = excluded.objetivo_negocio_12m, atualizado_em = now();
  select count(*) into v_n from public.sinais_diarios where snapshot_date = p_date;

  return jsonb_build_object('build', v_build, 'presencas', v_pres, 'carga', public.processar_carga(p_date, v_n, true));
end $function$;

-- 5. v_card_fila (versão original) -----------------
CREATE OR REPLACE VIEW cx_v1.v_card_fila AS
 SELECT f.snapshot_date,
    f.user_id,
    initcap(split_part(COALESCE(NULLIF(c.full_name, ''::text), fi.aluno_nome), ' '::text, 1)) AS primeiro_nome,
    f.turma_nome,
    t.lider_nome,
    f.lider_email,
    f.color_final,
    f.reason_codes,
    f.reasons,
    f.proxima_mentoria_date,
    replace(replace(f.proxima_mentoria_tipo, 'NCL | '::text, ''::text), ' | NCL'::text, ''::text) AS proxima_mentoria_tema,
    f.onboarding_stage,
    fi.telefone,
    fp.razao_entrar,
    fp.pratica_mev,
    fp.barreiras,
    fp.principal_barreira,
    fp.apoio_desejado,
    fp.objetivo_clinico_12m,
    fp.objetivo_negocio_12m
   FROM cx_v1.mart_cx_fila_diaria f
     LEFT JOIN cx_v1.raw_lw_student_contact c ON c.user_id = f.user_id
     LEFT JOIN cx_v1.raw_notion_fichas fi ON fi.notion_ficha_id = f.notion_ficha_id
     LEFT JOIN cx_v1.raw_notion_turmas t ON t.notion_turma_id = f.notion_turma_id
     LEFT JOIN LATERAL ( SELECT p.notion_resposta_id,
            p.lw_user_id,
            p.email,
            p.respondido_em,
            p.razao_entrar,
            p.pratica_mev,
            p.barreiras,
            p.principal_barreira,
            p.apoio_desejado,
            p.objetivo_clinico_12m,
            p.objetivo_negocio_12m,
            p.estado_onboarding,
            p.extracted_at
           FROM cx_v1.raw_notion_form_perfil p
          WHERE p.lw_user_id = f.user_id OR lower(p.email) = lower(c.email)
          ORDER BY p.respondido_em DESC NULLS LAST
         LIMIT 1) fp ON true
  WHERE f.has_signal;

-- 6. Dados: volta o texto antigo ----------------------------------------
update public.sinais_diarios d
   set proxima_mentoria_tema = replace(replace(s.tipo, 'NCL | ', ''), ' | NCL', '')
  from cx_v1.seed_cx_mentoria_tipo_modulo s
 where d.proxima_mentoria_tema = s.tema_curto;

update public.presencas_mentoria p
   set tema = replace(replace(s.tipo, 'NCL | ', ''), ' | NCL', '')
  from cx_v1.seed_cx_mentoria_tipo_modulo s
 where p.tema = s.tema_curto;

-- 7. Remove função e coluna --------------------------------------------
drop function if exists cx_v1.tema_mentoria(text);
alter table cx_v1.seed_cx_mentoria_tipo_modulo drop column if exists tema_curto;
