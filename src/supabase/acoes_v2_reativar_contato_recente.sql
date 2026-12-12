-- =====================================================================
-- Ações v2: admin reativa aluno pausado + fechar por "contato recente"
--
-- Problema 1: "Pausar novos tickets do aluno" não tinha volta pelo app.
--   A pausa errada (ex.: 08/12, achando que registrava o contato) ficava
--   valendo até 30-60 dias.
-- Solução 1: RPC reativar_aluno(p_user_id), só para admin. Encerra todas as
--   pausas ativas do aluno: guarda a data original em `ate_original`, põe
--   `ate` em ontem e registra quem e quando. A carga e a tela Silenciados
--   já filtram por `ate >= hoje`, então nada mais precisa mudar.
--
-- Problema 2: ticket aberto de aluno com quem a líder já falou sobre o tema
--   na semana não tinha motivo de fechamento certo.
-- Solução 2: novo motivo `contato_recente`, aceito em ticket `aberto`.
--   Fecha sem contato (contatado_em fica nulo). Pela v_kpi_prazo, fechado
--   sem contato até o prazo sai do denominador, como os outros sem contato.
--
-- Limite conhecido: `contato_recente` quebra a sequência de `mensagem_extra`
--   usada em max_ciclos_sem_resposta (o contador recomeça).
-- Para desfazer: acoes_v2_reativar_contato_recente_reverter.sql
-- =====================================================================

-- 1. REATIVAR ALUNO ----------------------------------------------------

alter table public.silenciamentos
  add column ate_original  date,
  add column encerrado_em  timestamptz,
  add column encerrado_por text;

create or replace function public.reativar_aluno(p_user_id text)
returns integer
language plpgsql
security definer
set search_path to ''
as $function$
declare n integer;
begin
  if public.papel_atual() is distinct from 'admin' then
    raise exception 'Só admin pode reativar os tickets de um aluno.' using errcode = '42501';
  end if;
  update public.silenciamentos
     set ate_original  = coalesce(ate_original, ate),
         ate           = public.hoje_sp() - 1,
         encerrado_em  = now(),
         encerrado_por = public.email_atual()
   where user_id = p_user_id
     and ate >= public.hoje_sp();
  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'Este aluno não tem pausa ativa.';
  end if;
  return n;
end $function$;

revoke all on function public.reativar_aluno(text) from public, anon;
grant execute on function public.reativar_aluno(text) to authenticated;

-- 2. MOTIVO contato_recente --------------------------------------------

alter table public.tickets
  drop constraint tickets_motivo_fechamento_check,
  add  constraint tickets_motivo_fechamento_check check (motivo_fechamento = any (array[
    'respondeu', 'mensagem_extra', 'cancelou', 'fora_do_escopo', 'ticket_indevido',
    'contato_recente', 'voltou_sem_contato', 'saiu_da_populacao', 'preventivo_expirou'])),
  drop constraint tickets_check1,
  add  constraint tickets_check1 check (status = 'aberto' or contatado_em is not null
    or motivo_fechamento = any (array['cancelou', 'fora_do_escopo', 'ticket_indevido',
      'contato_recente', 'voltou_sem_contato', 'saiu_da_populacao', 'preventivo_expirou']));

create or replace function public.fechar_ticket(p_ticket_id uuid, p_motivo text)
 returns tickets
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  quem  text        := public.email_atual();
  agora timestamptz := now();
  t     public.tickets;
begin
  if public.papel_atual() is null then
    raise exception 'Acesso restrito à equipe de CX.' using errcode = '42501';
  end if;
  if p_motivo is null or p_motivo not in
     ('respondeu', 'mensagem_extra', 'cancelou', 'fora_do_escopo', 'ticket_indevido', 'contato_recente') then
    raise exception 'Motivo inválido: %', p_motivo;
  end if;
  update public.tickets
     set status = 'fechado', fechado_em = agora, fechado_por = quem, motivo_fechamento = p_motivo
   where id = p_ticket_id
     and (status = 'contatado'
          or (status = 'aberto' and p_motivo in ('cancelou', 'fora_do_escopo', 'ticket_indevido', 'contato_recente')))
  returning * into t;
  if not found then
    raise exception 'Ticket não encontrado ou não pode ser fechado com o motivo %.', p_motivo;
  end if;
  insert into public.ticket_eventos (ticket_id, tipo, por_email, em, detalhe)
  values (t.id, 'fechado', quem, agora, p_motivo);
  return t;
end $function$;
