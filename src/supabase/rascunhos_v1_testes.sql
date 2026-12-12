-- =====================================================================
-- Testes de rascunhos_v1.sql
--
-- Como rodar: no MESMO comando, cole rascunhos_v1.sql e depois este bloco.
-- O bloco termina SEMPRE com um erro proposital ("RELATORIO ..."), que desfaz
-- tudo: a migração, os rascunhos de teste e qualquer outra mudança.
-- Nada fica gravado no banco. O relatório vem na mensagem do erro.
--
-- Não altera tickets: o caso D2 compara um hash da tabela antes e depois.
-- =====================================================================

do $teste$
declare
  rel        text[] := '{}';
  t1         uuid;   -- ticket aberto da NCL68 (tem presenças)
  t2         uuid;   -- ticket aberto da NCL69 (turma sem mentorias ainda)
  t_cont     uuid;   -- ticket que não está aberto (contatado ou fechado)
  nome_t1    text;
  negocio_t1 text;
  n          int;
  n_abertos  int;
  r          public.rascunhos;
  v          text;
  antes      text;
  depois     text;
  analista   constant text := '{"email":"lider@exemplo.com","role":"authenticated"}';
  estranho   constant text := '{"email":"alguem@gmail.com","role":"authenticated"}';
begin
  begin
    -- PREPARAÇÃO (postgres) -------------------------------------------
    select md5(string_agg(t::text, '|' order by t.id)) into antes from public.tickets t;
    select count(*) into n_abertos from public.tickets where status = 'aberto';
    select id into t1 from public.tickets where status = 'aberto' and cohort = 'NCL68' order by id limit 1;
    select id into t2 from public.tickets where status = 'aberto' and cohort = 'NCL69' order by id limit 1;
    -- ticket que não está aberto: contatado se houver, senão fechado
    select id into t_cont from public.tickets where status <> 'aberto'
     order by (status = 'contatado') desc, id limit 1;
    select c.nome, p.objetivo_negocio_12m into nome_t1, negocio_t1
      from public.tickets t
      left join public.alunos_contato c on c.user_id = t.user_id
      left join public.alunos_perfil p on p.user_id = t.user_id
     where t.id = t1;

    -- A. N8N (service_role) ------------------------------------------
    execute 'set local role service_role';

    n := public.criar_pedidos_rascunho();
    rel := rel || format('%s A1 cria um pedido por ticket aberto: %s de %s',
                         case when n = n_abertos then 'OK   ' else 'FALHA' end, n, n_abertos);

    n := public.criar_pedidos_rascunho();
    rel := rel || format('%s A2 segunda chamada não duplica: %s novos',
                         case when n = 0 then 'OK   ' else 'FALHA' end, n);

    select count(*) into n from public.pegar_pedidos_rascunho(50) x
     where x.status = 'gerando' and x.tentativas = 1;
    rel := rel || format('%s A3 pegar entrega os pedidos marcados como gerando: %s',
                         case when n = n_abertos then 'OK   ' else 'FALHA' end, n);

    select count(*) into n from public.pegar_pedidos_rascunho(50);
    rel := rel || format('%s A4 pedido em geração não é entregue de novo: %s',
                         case when n = 0 then 'OK   ' else 'FALHA' end, n);

    select entrada_sem_plataforma into v from public.v_rascunho_entrada where ticket_id = t1;
    rel := rel || format('%s A5 entrada sem nome, com marcadores e sem telefone',
      case when v like 'Aluno: [Nome]. Líder: [Líder].%'
            and position('{{PLATAFORMA}}' in v) > 0
            and (nome_t1 is null or position(nome_t1 in v) = 0)
            and position('+55' in v) = 0
           then 'OK   ' else 'FALHA' end);
    rel := rel || format('%s A6 entrada sem objetivo de negócio',
      case when negocio_t1 is null or position(negocio_t1 in v) = 0 then 'OK   ' else 'FALHA' end);
    rel := rel || format('%s A10 próxima mentoria traz o módulo (quando é maior que 0)',
      case when (select coalesce(s.proxima_mentoria_modulo, 0) from public.tickets t
                   left join public.sinais_diarios s on s.user_id = t.user_id and s.snapshot_date = t.ultima_carga
                  where t.id = t1) > 0
           then case when v ~ 'Próxima mentoria: [^\n]*\(Módulo \d+\)\.' then 'OK   ' else 'FALHA' end
           else case when v !~ '\(Módulo 0\)' then 'OK   ' else 'FALHA' end
      end);
    -- Só as linhas de turma e próxima mentoria: o relatório não traz o perfil do aluno.
    rel := rel || ('      LINHA TURMA NCL68: ' || coalesce(substring(v from 'Turma [^\n]*'), '(vazia)'));
    rel := rel || ('      LINHA PROXIMA NCL68: ' || coalesce(substring(v from 'Próxima mentoria: [^\n]*'), '(vazia)'));
    select entrada_sem_plataforma into v from public.v_rascunho_entrada where ticket_id = t2;
    rel := rel || format('%s A11 linha da turma mostra o início só se a turma não começou: %s',
      case (select sign(tn.inicio_date - public.hoje_sp()) from public.tickets t
              left join public.turmas_notion tn on tn.turma_nome = t.cohort where t.id = t2)
        when 1  then case when v ~ 'Turma \S+, começa em \d\d/\d\d/\d{4}\.' then 'OK   ' else 'FALHA' end
        when 0  then case when v ~ 'Turma \S+, começa hoje\.' then 'OK   ' else 'FALHA' end
        else         case when v !~ 'começa (em|hoje)' then 'OK   ' else 'FALHA' end
      end,
      substring(v from 'Turma [^\n]*'));
    rel := rel || ('      LINHA PROXIMA NCL69: ' || coalesce(substring(v from 'Próxima mentoria: [^\n]*'), '(vazia)'));

    update public.rascunhos
       set status = 'pronto', texto = 'Oi, [Nome]! Texto de teste.', gerado_em = now(),
           modelo = 'gpt-6-luna', prompt_versao = 'v3_1'
     where ticket_id in (t1, t2) and status = 'gerando';
    get diagnostics n = row_count;
    rel := rel || format('%s A7 n8n grava o resultado: %s rascunhos prontos',
                         case when n = 2 then 'OK   ' else 'FALHA' end, n);

    begin
      insert into public.rascunhos (ticket_id, versao) values (t1, 99);
      rel := rel || 'FALHA A8 aceitou dois rascunhos ativos no mesmo ticket'::text;
    exception when unique_violation then
      rel := rel || 'OK    A8 recusa dois rascunhos ativos no mesmo ticket'::text;
    end;

    begin
      update public.rascunhos set texto = null where ticket_id = t2 and status = 'pronto';
      rel := rel || 'FALHA A9 aceitou rascunho pronto sem texto'::text;
    exception when check_violation then
      rel := rel || 'OK    A9 recusa rascunho pronto sem texto'::text;
    end;

    reset role;

    -- B. ANALISTA DA EQUIPE (authenticated) --------------------------
    perform set_config('request.jwt.claims', analista, true);
    execute 'set local role authenticated';

    select count(*) into n from public.rascunhos;
    rel := rel || format('%s B1 analista lê os rascunhos: %s',
                         case when n = n_abertos then 'OK   ' else 'FALHA' end, n);

    begin
      insert into public.rascunhos (ticket_id, versao) values (t_cont, 1);
      rel := rel || 'FALHA B2 analista gravou direto na tabela'::text;
    exception when insufficient_privilege then
      rel := rel || 'OK    B2 analista não grava direto na tabela'::text;
    end;

    begin
      update public.rascunhos set texto = 'x' where ticket_id = t1;
      rel := rel || 'FALHA B3 analista alterou direto na tabela'::text;
    exception when insufficient_privilege then
      rel := rel || 'OK    B3 analista não altera direto na tabela'::text;
    end;

    begin
      perform 1 from public.v_rascunho_entrada limit 1;
      rel := rel || 'FALHA B4 analista leu a view de entrada'::text;
    exception when insufficient_privilege then
      rel := rel || 'OK    B4 analista não lê a view de entrada'::text;
    end;

    begin
      perform public.criar_pedidos_rascunho();
      rel := rel || 'FALHA B5 analista chamou função do n8n'::text;
    exception when insufficient_privilege then
      rel := rel || 'OK    B5 analista não chama função do n8n'::text;
    end;

    r := public.pedir_rascunho(t1);
    select x.status into v from public.rascunhos x where x.ticket_id = t1 and x.versao = 1;
    rel := rel || format('%s B6 pedir outra versão: versão %s %s por %s; anterior %s',
      case when r.versao = 2 and r.status = 'pendente' and r.pedido_por = 'lider@exemplo.com'
                and v = 'descartado' then 'OK   ' else 'FALHA' end,
      r.versao, r.status, r.pedido_por, v);

    begin
      perform public.pedir_rascunho(t1);
      rel := rel || 'FALHA B7 aceitou pedido enquanto outro é gerado'::text;
    exception when others then
      rel := rel || format('%s B7 recusa pedido enquanto outro é gerado: %s',
                           case when sqlerrm like 'Já tem um rascunho%' then 'OK   ' else 'FALHA' end, sqlerrm);
    end;

    -- simula o n8n terminando, e pede de novo até bater no limite de 3 por dia
    reset role; execute 'set local role service_role';
    update public.rascunhos set status = 'pronto', texto = 'v', gerado_em = now() where ticket_id = t1 and status = 'pendente';
    reset role; execute 'set local role authenticated';
    perform public.pedir_rascunho(t1);
    reset role; execute 'set local role service_role';
    update public.rascunhos set status = 'pronto', texto = 'v', gerado_em = now() where ticket_id = t1 and status = 'pendente';
    reset role; execute 'set local role authenticated';
    perform public.pedir_rascunho(t1);
    reset role; execute 'set local role service_role';
    update public.rascunhos set status = 'pronto', texto = 'v', gerado_em = now() where ticket_id = t1 and status = 'pendente';
    reset role; execute 'set local role authenticated';
    begin
      perform public.pedir_rascunho(t1);
      rel := rel || 'FALHA B8 aceitou o 4º pedido no mesmo dia'::text;
    exception when others then
      rel := rel || format('%s B8 limite de 3 pedidos por dia: %s',
                           case when sqlerrm like 'Limite de 3%' then 'OK   ' else 'FALHA' end, sqlerrm);
    end;

    begin
      perform public.pedir_rascunho(t_cont);
      rel := rel || 'FALHA B9 gerou rascunho para ticket contatado'::text;
    exception when others then
      rel := rel || format('%s B9 recusa ticket que não está aberto: %s',
                           case when sqlerrm like 'Só dá para gerar%' then 'OK   ' else 'FALHA' end, sqlerrm);
    end;

    select id into n from public.rascunhos where ticket_id = t2 and status = 'pronto';
    r := public.registrar_envio(n, '  Oi, Fulano! Texto editado pela líder.  ');
    rel := rel || format('%s B10 registrar envio: por %s, texto "%s"',
      case when r.enviado_por = 'lider@exemplo.com' and r.enviado_em is not null
                and r.texto_enviado = 'Oi, Fulano! Texto editado pela líder.' then 'OK   ' else 'FALHA' end,
      r.enviado_por, r.texto_enviado);

    begin
      perform public.pedir_rascunho(t2);
      rel := rel || 'FALHA B11 aceitou nova versão depois do envio'::text;
    exception when others then
      rel := rel || format('%s B11 recusa nova versão depois do envio: %s',
                           case when sqlerrm like 'A mensagem deste ticket já foi enviada%' then 'OK   ' else 'FALHA' end, sqlerrm);
    end;

    begin
      perform public.registrar_envio(n, '   ');
      rel := rel || 'FALHA B12 aceitou envio vazio'::text;
    exception when others then
      rel := rel || format('%s B12 recusa envio vazio: %s',
                           case when sqlerrm = 'A mensagem está vazia.' then 'OK   ' else 'FALHA' end, sqlerrm);
    end;

    select id into n from public.rascunhos where ticket_id = t1 and versao = 1;
    begin
      perform public.registrar_envio(n, 'texto');
      rel := rel || 'FALHA B13 registrou envio de rascunho descartado'::text;
    exception when others then
      rel := rel || format('%s B13 recusa envio de rascunho descartado: %s',
                           case when sqlerrm like 'Rascunho não encontrado%' then 'OK   ' else 'FALHA' end, sqlerrm);
    end;

    reset role;

    -- C. FORA DA EQUIPE E SEM LOGIN ------------------------------------
    perform set_config('request.jwt.claims', estranho, true);
    execute 'set local role authenticated';

    select count(*) into n from public.rascunhos;
    rel := rel || format('%s C1 e-mail fora da equipe não vê rascunhos: %s',
                         case when n = 0 then 'OK   ' else 'FALHA' end, n);
    begin
      perform public.pedir_rascunho(t1);
      rel := rel || 'FALHA C2 e-mail fora da equipe pediu rascunho'::text;
    exception when others then
      rel := rel || format('%s C2 e-mail fora da equipe não pede rascunho: %s',
                           case when sqlerrm like 'Acesso restrito%' then 'OK   ' else 'FALHA' end, sqlerrm);
    end;
    reset role;

    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    execute 'set local role anon';
    begin
      perform 1 from public.rascunhos limit 1;
      rel := rel || 'FALHA C3 sem login leu rascunhos'::text;
    exception when insufficient_privilege then
      rel := rel || 'OK    C3 sem login não lê rascunhos'::text;
    end;
    begin
      perform public.pedir_rascunho(t1);
      rel := rel || 'FALHA C4 sem login pediu rascunho'::text;
    exception when insufficient_privilege then
      rel := rel || 'OK    C4 sem login não chama funções'::text;
    end;
    reset role;

    -- D. LIMPEZA AUTOMÁTICA E TICKETS INTACTOS --------------------------
    insert into public.rascunhos (ticket_id, versao) values (t_cont, 1);
    execute 'set local role service_role';
    perform count(*) from public.pegar_pedidos_rascunho(50);
    reset role;
    select status into v from public.rascunhos where ticket_id = t_cont;
    rel := rel || format('%s D1 pedido de ticket que não está aberto é descartado: %s',
                         case when v = 'descartado' then 'OK   ' else 'FALHA' end, v);

    select md5(string_agg(t::text, '|' order by t.id)) into depois from public.tickets t;
    rel := rel || format('%s D2 tabela tickets não mudou',
                         case when antes = depois then 'OK   ' else 'FALHA' end);

  exception when others then
    rel := rel || ('FALHA ERRO INESPERADO: ' || sqlerrm);
  end;

  -- Erro proposital: desfaz a migração e todos os dados de teste.
  raise exception using message = E'RELATORIO (tudo foi desfeito)\n' || array_to_string(rel, E'\n');
end
$teste$;
