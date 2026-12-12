-- =====================================================================
-- Fila de engajamento do CX — controle de acesso (proposta)
-- Supabase: engajamento-cx
--
-- Modelo: só quem está na tabela `equipe` (ativo) entra.
--   analista: vê tudo, registra contato, fecha ticket.
--   admin:    tudo do analista + gerencia a equipe e os feriados pela tela.
-- O n8n grava com service_role e não passa pelo RLS.
--
-- PARTE A é independente do modelo de tickets.
-- PARTE B supõe as tabelas `tickets` e `ticket_eventos` com os nomes de
-- colunas usados hoje no app; ajuste aos nomes finais.
-- Os grants padrão do Supabase dão ALL (inclusive TRUNCATE, que ignora RLS)
-- a anon e authenticated; por isso cada tabela revoga tudo e concede só o necessário.
-- =====================================================================


-- ---------------------------------------------------------------------
-- PARTE A — equipe, funções auxiliares e feriados
-- ---------------------------------------------------------------------

create table public.equipe (
  email          text primary key,
  nome           text,
  papel          text not null check (papel in ('analista', 'admin')),
  ativo          boolean not null default true,
  adicionado_por text not null default 'sistema',
  adicionado_em  timestamptz not null default now(),
  alterado_por   text,
  alterado_em    timestamptz,
  constraint equipe_email_mev check (email = lower(email) and email like '%@mevbrasil.com')
);

comment on table public.equipe is
  'Quem acessa a fila. Remover = ativo false (nunca apagar, para manter o histórico).';

-- E-mail de quem está logado, tirado do JWT do Supabase Auth.
create or replace function public.email_atual()
returns text
language sql stable
set search_path = ''
as $$ select lower(coalesce(auth.jwt() ->> 'email', '')) $$;

-- Papel de quem está logado: 'admin', 'analista' ou null (sem acesso).
-- security definer para não cair no RLS da própria tabela equipe.
create or replace function public.papel_atual()
returns text
language sql stable security definer
set search_path = ''
as $$
  select e.papel
    from public.equipe e
   where e.ativo
     and e.email = public.email_atual()
$$;

-- Carimba autoria, impede troca de e-mail e garante pelo menos um admin ativo.
create or replace function public.equipe_antes_gravar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  quem text := nullif(public.email_atual(), '');
begin
  new.email := lower(trim(new.email));

  if tg_op = 'INSERT' then
    new.adicionado_por := coalesce(quem, 'sistema');
    new.adicionado_em  := now();
    new.alterado_por   := null;
    new.alterado_em    := null;
    return new;
  end if;

  if new.email <> old.email then
    raise exception 'Não é possível trocar o e-mail. Desative e adicione de novo.';
  end if;

  new.adicionado_por := old.adicionado_por;
  new.adicionado_em  := old.adicionado_em;
  new.alterado_por   := coalesce(quem, 'sistema');
  new.alterado_em    := now();

  if old.ativo and old.papel = 'admin'
     and not (new.ativo and new.papel = 'admin') then
    perform 1
       from public.equipe
      where ativo and papel = 'admin' and email <> old.email
        for update;
    if not found then
      raise exception 'A equipe precisa de pelo menos um admin ativo.';
    end if;
  end if;

  return new;
end
$$;

create trigger equipe_antes_gravar
before insert or update on public.equipe
for each row execute function public.equipe_antes_gravar();

alter table public.equipe enable row level security;
revoke all on public.equipe from anon, authenticated;
grant select, insert, update on public.equipe to authenticated;

create policy equipe_ler on public.equipe
  for select to authenticated
  using ((select public.papel_atual()) is not null);

create policy equipe_incluir on public.equipe
  for insert to authenticated
  with check ((select public.papel_atual()) = 'admin');

create policy equipe_alterar on public.equipe
  for update to authenticated
  using ((select public.papel_atual()) = 'admin')
  with check ((select public.papel_atual()) = 'admin');


-- Feriados nacionais (pontos facultativos ficam de fora até a empresa decidir).
create table public.feriados (
  data date primary key,
  nome text not null
);

alter table public.feriados enable row level security;
revoke all on public.feriados from anon, authenticated;
grant select, insert, update, delete on public.feriados to authenticated;

create policy feriados_ler on public.feriados
  for select to authenticated
  using ((select public.papel_atual()) is not null);

create policy feriados_admin on public.feriados
  for all to authenticated
  using ((select public.papel_atual()) = 'admin')
  with check ((select public.papel_atual()) = 'admin');

insert into public.feriados (data, nome) values
  ('2026-01-01', 'Confraternização Universal'),
  ('2026-04-03', 'Sexta-feira Santa'),
  ('2026-04-21', 'Tiradentes'),
  ('2026-05-01', 'Dia do Trabalho'),
  ('2026-09-07', 'Independência'),
  ('2026-10-12', 'Nossa Senhora Aparecida'),
  ('2026-11-02', 'Finados'),
  ('2026-11-15', 'Proclamação da República'),
  ('2026-11-20', 'Consciência Negra'),
  ('2026-12-25', 'Natal'),
  ('2027-01-01', 'Confraternização Universal'),
  ('2027-03-26', 'Sexta-feira Santa'),
  ('2027-04-21', 'Tiradentes'),
  ('2027-05-01', 'Dia do Trabalho'),
  ('2027-09-07', 'Independência'),
  ('2027-10-12', 'Nossa Senhora Aparecida'),
  ('2027-11-02', 'Finados'),
  ('2027-11-15', 'Proclamação da República'),
  ('2027-11-20', 'Consciência Negra'),
  ('2027-12-25', 'Natal');

-- Soma n dias úteis (seg–sex, fora de feriados) a uma data.
create or replace function public.somar_dias_uteis(inicio date, n int)
returns date
language plpgsql stable
set search_path = ''
as $$
declare
  d date := inicio;
  contados int := 0;
begin
  while contados < n loop
    d := d + 1;
    if extract(isodow from d) < 6
       and not exists (select 1 from public.feriados f where f.data = d) then
      contados := contados + 1;
    end if;
  end loop;
  return d;
end
$$;

revoke execute on function public.email_atual()            from public, anon;
revoke execute on function public.papel_atual()            from public, anon;
revoke execute on function public.equipe_antes_gravar()    from public, anon, authenticated;
revoke execute on function public.somar_dias_uteis(date, int) from public, anon;
grant  execute on function public.email_atual()            to authenticated;
grant  execute on function public.papel_atual()            to authenticated;
grant  execute on function public.somar_dias_uteis(date, int) to authenticated;


-- Primeiro admin: rodar UMA vez, no SQL Editor.
-- insert into public.equipe (email, nome, papel)
-- values ('<e-mail do primeiro admin>@mevbrasil.com', '<nome>', 'admin');


-- ---------------------------------------------------------------------
-- PARTE B — tickets e histórico (ajustar aos nomes finais do modelo)
-- ---------------------------------------------------------------------
-- Colunas usadas abaixo, em tickets: id, status, contatado_em, contatado_por,
-- canal_contato, observacao, conferir_ate, fechado_em, fechado_por,
-- motivo_fechamento.
-- Em ticket_eventos: ticket_id, tipo, por_email, em, detalhe
-- (id e em com default no banco).

alter table public.tickets        enable row level security;
alter table public.ticket_eventos enable row level security;

-- O app só lê; grava apenas pelas funções abaixo.
revoke all on public.tickets, public.ticket_eventos from anon, authenticated;
grant select on public.tickets, public.ticket_eventos to authenticated;

create policy tickets_ler on public.tickets
  for select to authenticated
  using ((select public.papel_atual()) is not null);

create policy eventos_ler on public.ticket_eventos
  for select to authenticated
  using ((select public.papel_atual()) is not null);

-- Registrar contato: ticket aberto -> contatado, com autoria do JWT,
-- conferir_ate = data do contato (São Paulo) + 2 dias úteis, e evento no histórico.
create or replace function public.registrar_contato(
  p_ticket_id  uuid,
  p_canal      text,
  p_observacao text default null
)
returns public.tickets
language plpgsql security definer
set search_path = ''
as $$
declare
  quem  text        := public.email_atual();
  agora timestamptz := now();
  obs   text        := nullif(left(trim(coalesce(p_observacao, '')), 140), '');
  t     public.tickets;
begin
  if public.papel_atual() is null then
    raise exception 'Acesso restrito à equipe de CX.' using errcode = '42501';
  end if;
  if p_canal is null or p_canal not in ('whatsapp', 'telefone', 'outro') then
    raise exception 'Canal inválido: %', p_canal;
  end if;

  update public.tickets
     set status        = 'contatado',
         contatado_em  = agora,
         contatado_por = quem,
         canal_contato = p_canal,
         observacao    = obs,
         conferir_ate  = public.somar_dias_uteis((agora at time zone 'America/Sao_Paulo')::date, 2)
   where id = p_ticket_id
     and status = 'aberto'
  returning * into t;

  if not found then
    raise exception 'Ticket não encontrado ou não está aberto.';
  end if;

  insert into public.ticket_eventos (ticket_id, tipo, por_email, em, detalhe)
  values (t.id, 'contato', quem, agora, obs);

  return t;
end
$$;

-- Fechar ticket: contatado -> fechado, com motivo e autoria do JWT.
create or replace function public.fechar_ticket(
  p_ticket_id uuid,
  p_motivo    text
)
returns public.tickets
language plpgsql security definer
set search_path = ''
as $$
declare
  quem  text        := public.email_atual();
  agora timestamptz := now();
  t     public.tickets;
begin
  if public.papel_atual() is null then
    raise exception 'Acesso restrito à equipe de CX.' using errcode = '42501';
  end if;
  if p_motivo is null or p_motivo not in ('respondeu', 'mensagem_extra') then
    raise exception 'Motivo inválido: %', p_motivo;
  end if;

  update public.tickets
     set status            = 'fechado',
         fechado_em        = agora,
         fechado_por       = quem,
         motivo_fechamento = p_motivo
   where id = p_ticket_id
     and status = 'contatado'
  returning * into t;

  if not found then
    raise exception 'Ticket não encontrado ou não está contatado.';
  end if;

  insert into public.ticket_eventos (ticket_id, tipo, por_email, em, detalhe)
  values (t.id, 'fechado', quem, agora, p_motivo);

  return t;
end
$$;

revoke execute on function public.registrar_contato(uuid, text, text) from public, anon;
revoke execute on function public.fechar_ticket(uuid, text)          from public, anon;
grant  execute on function public.registrar_contato(uuid, text, text) to authenticated;
grant  execute on function public.fechar_ticket(uuid, text)          to authenticated;
