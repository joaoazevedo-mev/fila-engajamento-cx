-- =====================================================================
-- Rascunho de mensagem com IA: tabela, funções e view de entrada (v1)
-- Especificação: documento interno da MEVBrasil
--
-- Só cria objetos novos. NÃO altera tickets, v_fila, processar_carga,
-- nem nenhuma tabela, função ou rotina que já existe.
-- Para desfazer: rascunhos_v1_reverter.sql
--
-- Quem chama o quê:
--   app (authenticated): lê rascunhos; chama pedir_rascunho e registrar_envio
--   n8n (service_role):  chama criar_pedidos_rascunho e pegar_pedidos_rascunho,
--                        lê v_rascunho_entrada e grava o resultado direto em rascunhos
--
-- Atenção: no Supabase, objetos novos no schema public nascem com permissão
-- total para anon e authenticated (default privileges). Por isso cada objeto
-- abaixo tem revoke explícito.
-- =====================================================================


-- 1. TABELA ------------------------------------------------------------

create table public.rascunhos (
  id             bigint generated always as identity primary key,
  -- on delete cascade: se um reprocessamento apagar o ticket, o rascunho vai junto
  -- e a rotina do banco não trava por causa desta tabela.
  ticket_id      uuid not null references public.tickets(id) on delete cascade,
  versao         int  not null,
  status         text not null default 'pendente'
                 check (status in ('pendente', 'gerando', 'pronto', 'reprovado', 'erro', 'descartado')),
  pedido_em      timestamptz not null default now(),
  pedido_por     text not null default 'sistema',   -- 'sistema' ou e-mail da analista
  entrada        text,                              -- texto exato enviado ao modelo
  prompt_versao  text,                              -- ex.: v3_1
  modelo         text,                              -- ex.: gpt-6-luna
  texto          text,                              -- rascunho gerado
  checagens      jsonb,                             -- problemas das checagens automáticas
  tentativas     int  not null default 0,           -- chamadas feitas para este pedido
  erro           text,
  custo_usd      numeric(10, 6),
  latencia_ms    int,
  gerado_em      timestamptz,
  texto_enviado  text,                              -- o que a líder realmente mandou
  enviado_em     timestamptz,
  enviado_por    text,
  atualizado_em  timestamptz not null default now(),
  constraint rascunhos_versao_unica unique (ticket_id, versao),
  constraint rascunhos_pronto_tem_texto
    check (status <> 'pronto' or (texto is not null and gerado_em is not null)),
  constraint rascunhos_envio_completo
    check ((enviado_em is null) = (texto_enviado is null) and (enviado_em is null) = (enviado_por is null))
);

comment on table public.rascunhos is
  'Rascunhos de WhatsApp gerados pela IA para tickets abertos. Também é a fila de pedidos do n8n.';

-- No máximo um rascunho ativo por ticket.
create unique index rascunhos_um_ativo_por_ticket
  on public.rascunhos (ticket_id)
  where status in ('pendente', 'gerando', 'pronto', 'erro');

-- Busca rápida dos pedidos pelo n8n.
create index rascunhos_fila_n8n
  on public.rascunhos (pedido_em)
  where status in ('pendente', 'gerando', 'erro');

-- atualizado_em sempre reflete a última mudança (usado para destravar pedidos presos).
create function public.rascunhos_tocar()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.atualizado_em := now();
  return new;
end $$;

create trigger rascunhos_tocar
  before update on public.rascunhos
  for each row execute function public.rascunhos_tocar();

-- Acesso: equipe lê; ninguém do app grava direto (só pelas funções).
alter table public.rascunhos enable row level security;

revoke all on public.rascunhos from anon, authenticated;
grant select on public.rascunhos to authenticated;
revoke all on sequence public.rascunhos_id_seq from anon, authenticated;

create policy rascunhos_ler on public.rascunhos
  for select to authenticated
  using ((select public.papel_atual()) is not null);


-- 2. FUNÇÕES DO APP -----------------------------------------------------

-- A analista pede outra versão do rascunho.
create function public.pedir_rascunho(p_ticket_id uuid)
returns public.rascunhos
language plpgsql
security definer
set search_path = ''
as $$
declare
  quem         text := public.email_atual();
  st           text;
  atual        public.rascunhos;
  pedidos_hoje int;
  r            public.rascunhos;
begin
  if public.papel_atual() is null then
    raise exception 'Acesso restrito à equipe de CX.' using errcode = '42501';
  end if;

  -- Trava o ticket para dois cliques seguidos não criarem duas versões.
  select t.status into st from public.tickets t where t.id = p_ticket_id for update;
  if not found then
    raise exception 'Ticket não encontrado.';
  end if;
  if st <> 'aberto' then
    raise exception 'Só dá para gerar rascunho de ticket aberto, antes do primeiro contato.';
  end if;

  select * into atual from public.rascunhos x
   where x.ticket_id = p_ticket_id
     and x.status in ('pendente', 'gerando', 'pronto', 'erro');
  if found then
    if atual.status in ('pendente', 'gerando') then
      raise exception 'Já tem um rascunho sendo gerado para este ticket. Aguarde alguns minutos.';
    end if;
    if atual.enviado_em is not null then
      raise exception 'A mensagem deste ticket já foi enviada pelo app.';
    end if;
  end if;

  select count(*) into pedidos_hoje from public.rascunhos x
   where x.ticket_id = p_ticket_id
     and x.pedido_por <> 'sistema'
     and (x.pedido_em at time zone 'America/Sao_Paulo')::date = public.hoje_sp();
  if pedidos_hoje >= 3 then
    raise exception 'Limite de 3 novas versões por dia para este ticket.';
  end if;

  if atual.id is not null then
    update public.rascunhos set status = 'descartado' where id = atual.id;
  end if;

  insert into public.rascunhos (ticket_id, versao, pedido_por)
  values (
    p_ticket_id,
    (select coalesce(max(x.versao), 0) + 1 from public.rascunhos x where x.ticket_id = p_ticket_id),
    quem
  )
  returning * into r;

  return r;
end $$;

-- Grava o texto final quando a analista clica em "Abrir WhatsApp".
-- Pode ser chamada mais de uma vez: fica o último texto.
create function public.registrar_envio(p_rascunho_id bigint, p_texto text)
returns public.rascunhos
language plpgsql
security definer
set search_path = ''
as $$
declare
  quem text := public.email_atual();
  txt  text := nullif(trim(coalesce(p_texto, '')), '');
  r    public.rascunhos;
begin
  if public.papel_atual() is null then
    raise exception 'Acesso restrito à equipe de CX.' using errcode = '42501';
  end if;
  if txt is null then
    raise exception 'A mensagem está vazia.';
  end if;
  if length(txt) > 2000 then
    raise exception 'A mensagem passou de 2.000 caracteres.';
  end if;

  update public.rascunhos x
     set texto_enviado = txt,
         enviado_em    = now(),
         enviado_por   = quem
   where x.id = p_rascunho_id
     and x.status = 'pronto'
     and exists (select 1 from public.tickets t
                  where t.id = x.ticket_id and t.status in ('aberto', 'contatado'))
  returning * into r;

  if not found then
    raise exception 'Rascunho não encontrado, ainda não está pronto ou o ticket já foi fechado.';
  end if;
  return r;
end $$;

revoke all on function public.pedir_rascunho(uuid) from public, anon;
revoke all on function public.registrar_envio(bigint, text) from public, anon;
grant execute on function public.pedir_rascunho(uuid) to authenticated, service_role;
grant execute on function public.registrar_envio(bigint, text) to authenticated, service_role;


-- 3. FUNÇÕES DO N8N (só service_role) -----------------------------------

-- Depois da carga diária: cria um pedido para cada ticket aberto que nunca teve rascunho.
-- Ticket com rascunho reprovado ou descartado não ganha outro automático
-- (evita gastar todo dia com o mesmo caso); a analista pode pedir pelo app.
create function public.criar_pedidos_rascunho()
returns int
language sql
set search_path = ''
as $$
  with novos as (
    insert into public.rascunhos (ticket_id, versao)
    select t.id, 1
      from public.tickets t
     where t.status = 'aberto'
       and not exists (select 1 from public.rascunhos x where x.ticket_id = t.id)
    on conflict do nothing
    returning 1
  )
  select count(*)::int from novos;
$$;

-- A cada ciclo: descarta pedidos de tickets que não estão mais abertos e
-- entrega até p_limite pedidos para gerar, já marcados como 'gerando'.
-- Pega: pendentes, erros com menos de 3 tentativas e 'gerando' presos há 15+ minutos.
-- O n8n deve gravar o resultado com "where id = ... and status = 'gerando'".
create function public.pegar_pedidos_rascunho(p_limite int default 10)
returns setof public.rascunhos
language plpgsql
set search_path = ''
as $$
begin
  update public.rascunhos x
     set status = 'descartado'
   where x.status in ('pendente', 'gerando', 'erro')
     and not exists (select 1 from public.tickets t
                      where t.id = x.ticket_id and t.status = 'aberto');

  return query
  update public.rascunhos x
     set status = 'gerando',
         tentativas = x.tentativas + 1
   where x.id in (
     select y.id from public.rascunhos y
      where y.status = 'pendente'
         or (y.status = 'erro' and y.tentativas < 3)
         or (y.status = 'gerando' and y.atualizado_em < now() - interval '15 minutes')
      order by y.pedido_em
      limit greatest(1, least(coalesce(p_limite, 10), 50))
      for update skip locked
   )
  returning x.*;
end $$;

revoke all on function public.criar_pedidos_rascunho() from public, anon, authenticated;
revoke all on function public.pegar_pedidos_rascunho(int) from public, anon, authenticated;
grant execute on function public.criar_pedidos_rascunho() to service_role;
grant execute on function public.pegar_pedidos_rascunho(int) to service_role;


-- 4. VIEW DE ENTRADA ----------------------------------------------------
-- Monta o texto no formato dos casos de avaliação (evals/casos_v3.json).
-- Como nos evals, o modelo NÃO recebe nomes: a entrada leva [Nome] e [Líder],
-- e o n8n troca pelos nomes depois de gerar (colunas primeiro_nome e lider_primeiro_nome).
-- {{PLATAFORMA}} é preenchido pelo n8n com o progresso vindo da API da LearnWorlds.
-- Não traz telefone, e-mail, sobrenome nem perfil_objetivo_negocio_12m.

create view public.v_rascunho_entrada
with (security_invoker = true)
as
select
  t.id                                               as ticket_id,
  t.user_id,
  t.cohort                                           as turma,
  initcap(split_part(trim(c.nome), ' ', 1))          as primeiro_nome,
  split_part(trim(e.nome), ' ', 1)                   as lider_primeiro_nome,
  concat_ws(E'\n',
    'Aluno: [Nome]. Líder: [Líder].',
    -- Início da turma só quando ainda não começou (casos de risco de entrada nos evals:
    -- "Turma NCL71, começa em 18/01/2027."). Módulo 0 é a Abertura: não vira "(Módulo 0)".
    format('Turma %s%s. Hoje: %s.', t.cohort,
           case when tn.inicio_date > public.hoje_sp() then ', começa em ' || to_char(tn.inicio_date, 'DD/MM/YYYY')
                when tn.inicio_date = public.hoje_sp() then ', começa hoje'
                else '' end,
           to_char(public.hoje_sp(), 'DD/MM/YYYY')),
    'Motivo: ' || coalesce(t.motivos_texto, array_to_string(t.motivos, ', '))
      || coalesce('; última atividade na plataforma em ' || to_char(s.last_active_date, 'DD/MM'), '')
      || '.',
    'Mentorias da trilha: ' || coalesce(m.lista, 'a turma ainda não teve mentorias') || '.',
    'Plataforma: {{PLATAFORMA}}',
    'Próxima mentoria: '
      || coalesce(to_char(s.proxima_mentoria_date, 'DD/MM')
                  || coalesce(', a mentoria ' || s.proxima_mentoria_tema, '')
                  || case when s.proxima_mentoria_modulo > 0
                          then ' (Módulo ' || s.proxima_mentoria_modulo || ')' else '' end,
                  'sem data definida')
      || '.',
    'Onboarding: ' || case s.onboarding_stage
                        when 'fim'     then 'concluído'
                        when 'agendou' then 'agendado'
                        when 'perfil'  then 'perfil respondido'
                        when 'partida' then 'começou'
                        else 'sem etiqueta de onboarding'
                      end || '.',
    'Perfil: ' || case
      when p.respondido_em is null then 'não respondeu o formulário de perfil'
      else coalesce(nullif(concat_ws('; ',
             'razão de entrar = '     || p.razao_entrar,
             'prática MEV = '         || p.pratica_mev,
             'barreiras = '           || nullif(regexp_replace(
                                           regexp_replace(p.barreiras, '[\[\]"]', '', 'g'),
                                           '\s*[;,]\s*', ', ', 'g'), ''),
             'principal barreira = '  || p.principal_barreira,
             'apoio desejado = '      || p.apoio_desejado,
             'objetivo clínico = '    || p.objetivo_clinico_12m
           ), ''), 'respondeu o formulário, sem detalhes')
    end || '.'
  )                                                  as entrada_sem_plataforma
from public.tickets t
left join public.equipe e          on e.email = t.dona_email
left join public.alunos_contato c  on c.user_id = t.user_id
left join public.sinais_diarios s  on s.user_id = t.user_id and s.snapshot_date = t.ultima_carga
left join public.alunos_perfil p   on p.user_id = t.user_id
left join public.turmas_notion tn  on tn.turma_nome = t.cohort
left join lateral (
  select string_agg(
           case
             when x.presente                        then 'presente em '
             when x.presente is false and x.confirmado then 'faltou em '
             when x.presente is false               then 'sem presença registrada até agora em '
             else                                        'sem registro de presença da turma em '
           end
           || to_char(x.mentoria_data, 'DD/MM')
           || ' (a mentoria ' || coalesce(x.tema, 'sem tema')
           || coalesce(', Módulo ' || x.modulo_n, '') || ')',
           '; ' order by x.mentoria_data) as lista
    from public.presencas_mentoria x
   where x.user_id = t.user_id
     and x.turma = t.cohort
     and x.mentoria_data <= public.hoje_sp()
) m on true
where t.status = 'aberto';

comment on view public.v_rascunho_entrada is
  'Entrada do modelo para o rascunho, sem nomes nem contato. Só o n8n (service_role) lê.';

revoke all on public.v_rascunho_entrada from anon, authenticated;
grant select on public.v_rascunho_entrada to service_role;
