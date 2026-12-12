-- =====================================================================
-- Testes de rascunhos_v2_edicao.sql
--
-- Como rodar: no MESMO comando, cole rascunhos_v2_edicao.sql e depois este
-- bloco. O bloco termina SEMPRE com um erro proposital ("RELATORIO ..."), que
-- desfaz tudo: a migração, os envios de teste e qualquer outra mudança.
-- Nada fica gravado no banco. O relatório vem na mensagem do erro.
--
-- Precisa de um rascunho 'pronto' de ticket aberto ou contatado. Se não houver,
-- cria um num ticket aberto sem rascunho ativo (desfeito no final).
-- =====================================================================

do $teste$
declare
  rel       text[] := '{}';
  rid       bigint;
  tid       uuid;
  r         public.rascunhos;
  n         int;
  antes     text;
  depois    text;
  sugerido  constant text := E'Oi, Fulano! Sou a Carol, líder da turma.\nVocê consegue concluir o onboarding esta semana?';
  analista  constant text := '{"email":"lider@exemplo.com","role":"authenticated"}';
begin
  begin
    -- PREPARAÇÃO (postgres) -------------------------------------------
    select md5(string_agg(t::text, '|' order by t.id)) into antes from public.tickets t;

    select x.id into rid
      from public.rascunhos x join public.tickets t on t.id = x.ticket_id
     where x.status = 'pronto' and t.status in ('aberto', 'contatado')
     order by x.id limit 1;

    if rid is null then
      select t.id into tid from public.tickets t
       where t.status = 'aberto'
         and not exists (select 1 from public.rascunhos x
                          where x.ticket_id = t.id
                            and x.status in ('pendente', 'gerando', 'pronto', 'erro'))
       order by t.id limit 1;
      insert into public.rascunhos (ticket_id, versao, status, texto, gerado_em)
      values (tid,
              coalesce((select max(versao) from public.rascunhos where ticket_id = tid), 0) + 1,
              'pronto', 'Oi, [Nome]! Sou a [Líder], líder da turma.', now())
      returning id into rid;
      rel := rel || 'INFO  sem rascunho pronto no banco; criado um de teste'::text;
    end if;

    -- A. ESTRUTURA ------------------------------------------------------
    select count(*) into n from pg_proc p join pg_namespace s on s.oid = p.pronamespace
     where s.nspname = 'public' and p.proname = 'registrar_envio';
    rel := rel || format('%s A1 só uma registrar_envio no banco: %s',
                         case when n = 1 then 'OK   ' else 'FALHA' end, n);

    rel := rel || format('%s A2 anon não executa registrar_envio',
      case when not has_function_privilege('anon', 'public.registrar_envio(bigint, text, text)', 'execute')
                and has_function_privilege('authenticated', 'public.registrar_envio(bigint, text, text)', 'execute')
           then 'OK   ' else 'FALHA' end);

    -- B. ENVIO (analista logada) -----------------------------------------
    perform set_config('request.jwt.claims', analista, true);
    execute 'set local role authenticated';

    -- B1: chamada antiga, só 2 parâmetros (app de hoje)
    r := public.registrar_envio(rid, sugerido);
    rel := rel || format('%s B1 chamada com 2 parâmetros: editado %s, sugerido %s',
      case when r.editado is null and r.texto_sugerido is null and r.texto_enviado = sugerido
           then 'OK   ' else 'FALHA' end,
      coalesce(r.editado::text, 'nulo'), coalesce(r.texto_sugerido, 'nulo'));

    -- B2: sem edição; só espaços nas pontas e \r\n diferentes
    r := public.registrar_envio(rid, '  ' || replace(sugerido, E'\n', E'\r\n') || E'\n', sugerido);
    rel := rel || format('%s B2 mesmo texto (espaços e \r\n) não conta como editado: %s',
      case when r.editado = false then 'OK   ' else 'FALHA' end, coalesce(r.editado::text, 'nulo'));

    -- B3: com edição
    r := public.registrar_envio(rid, sugerido || ' Qualquer dúvida, me chama.', sugerido);
    rel := rel || format('%s B3 texto alterado conta como editado: %s',
      case when r.editado = true and r.texto_sugerido = sugerido then 'OK   ' else 'FALHA' end,
      coalesce(r.editado::text, 'nulo'));

    -- B4: "Abrir WhatsApp de novo" sem mandar o sugerido mantém o que já estava
    r := public.registrar_envio(rid, sugerido);
    rel := rel || format('%s B4 segunda chamada sem sugerido mantém o anterior: editado %s',
      case when r.texto_sugerido = sugerido and r.editado = false then 'OK   ' else 'FALHA' end,
      coalesce(r.editado::text, 'nulo'));

    -- B5: sugerido gigante
    begin
      perform public.registrar_envio(rid, 'texto', repeat('a', 4001));
      rel := rel || 'FALHA B5 aceitou texto sugerido com 4001 caracteres'::text;
    exception when others then
      rel := rel || format('%s B5 recusa sugerido acima de 4000: %s',
                           case when sqlerrm like 'O texto sugerido passou%' then 'OK   ' else 'FALHA' end, sqlerrm);
    end;

    -- B6: erros da v1 continuam iguais
    begin
      perform public.registrar_envio(rid, '   ', sugerido);
      rel := rel || 'FALHA B6 aceitou envio vazio'::text;
    exception when others then
      rel := rel || format('%s B6 recusa envio vazio: %s',
                           case when sqlerrm = 'A mensagem está vazia.' then 'OK   ' else 'FALHA' end, sqlerrm);
    end;

    -- B7: app não grava a coluna direto
    begin
      update public.rascunhos set texto_sugerido = 'x' where id = rid;
      get diagnostics n = row_count;
      rel := rel || format('%s B7 app não grava texto_sugerido direto: %s linha(s)',
                           case when n = 0 then 'OK   ' else 'FALHA' end, n);
    exception when others then
      rel := rel || format('OK    B7 app não grava texto_sugerido direto: %s', sqlerrm);
    end;

    reset role;

    -- C. TABELA -----------------------------------------------------------
    begin
      update public.rascunhos
         set texto_sugerido = 'x', texto_enviado = null, enviado_em = null, enviado_por = null
       where id = rid;
      rel := rel || 'FALHA C1 aceitou texto_sugerido sem envio'::text;
    exception when others then
      rel := rel || format('%s C1 recusa texto_sugerido sem envio: %s',
                           case when sqlerrm like '%rascunhos_sugerido_so_com_envio%' then 'OK   ' else 'FALHA' end, sqlerrm);
    end;

    select md5(string_agg(t::text, '|' order by t.id)) into depois from public.tickets t;
    rel := rel || format('%s C2 tabela tickets não mudou',
                         case when antes = depois then 'OK   ' else 'FALHA' end);

  exception when others then
    rel := rel || ('FALHA ERRO INESPERADO: ' || sqlerrm);
  end;

  -- Erro proposital: desfaz a migração e todos os dados de teste.
  raise exception using message = E'RELATORIO (tudo foi desfeito)\n' || array_to_string(rel, E'\n');
end
$teste$;
