-- Desfaz acoes_v2_reativar_contato_recente.sql
-- Antes: feche como ticket_indevido os tickets com motivo contato_recente,
-- senão as constraints antigas falham.
-- As pausas encerradas NÃO voltam a valer (ate fica em ontem); ate_original
-- é perdido ao apagar a coluna. Copie antes se precisar.

drop function if exists public.reativar_aluno(text);
alter table public.silenciamentos
  drop column ate_original, drop column encerrado_em, drop column encerrado_por;

alter table public.tickets
  drop constraint tickets_motivo_fechamento_check,
  add  constraint tickets_motivo_fechamento_check check (motivo_fechamento = any (array[
    'respondeu', 'mensagem_extra', 'cancelou', 'fora_do_escopo', 'ticket_indevido',
    'voltou_sem_contato', 'saiu_da_populacao', 'preventivo_expirou'])),
  drop constraint tickets_check1,
  add  constraint tickets_check1 check (status = 'aberto' or contatado_em is not null
    or motivo_fechamento = any (array['cancelou', 'fora_do_escopo', 'ticket_indevido',
      'voltou_sem_contato', 'saiu_da_populacao', 'preventivo_expirou']));
-- fechar_ticket: reaplicar a versão anterior (sem 'contato_recente' nas duas listas).
