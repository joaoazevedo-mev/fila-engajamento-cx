-- Desfaz ticket_verde_v1.sql.
-- build_fila_diaria, processar_carga e checar_entradas voltam exatamente às definições salvas pela migração
-- em cx_v1.backup_ticket_verde_v1 (versão de 03/12/2026).
--
-- Antes de rodar:
--   * desligue a chave e espere uma carga (update public.parametros set ticket_verde_ativo = false);
--   * trate os tickets verdes ainda abertos ou contatados (a cor 'verde' continua aceita depois do reverter);
--   * tickets fechados como 'preventivo_expirou' impedem a volta das constraints antigas: o passo 2 falha se existirem.
--     Nesse caso, mantenha as constraints novas (pule o passo 2).

-- 1. Funções
do $r$
declare r record;
begin
  if (select count(*) from cx_v1.backup_ticket_verde_v1) <> 3 then
    raise exception 'backup_ticket_verde_v1 não tem as 3 funções; nada foi desfeito';
  end if;
  for r in select def from cx_v1.backup_ticket_verde_v1 loop
    execute r.def;
  end loop;
end $r$;

-- 2. Constraints
alter table public.tickets drop constraint tickets_motivo_fechamento_check;
alter table public.tickets add constraint tickets_motivo_fechamento_check
  check (motivo_fechamento = any (array['respondeu','mensagem_extra','cancelou','fora_do_escopo','ticket_indevido',
                                        'voltou_sem_contato','saiu_da_populacao']));
alter table public.tickets drop constraint tickets_check1;
alter table public.tickets add constraint tickets_check1
  check (status = 'aberto' or contatado_em is not null
         or motivo_fechamento = any (array['cancelou','fora_do_escopo','ticket_indevido','voltou_sem_contato',
                                           'saiu_da_populacao']));

-- 3. Motivo, função auxiliar, chave e backup
delete from cx_v1.seed_cx_motivos where reason_code = 'conteudo_pendente';
alter table cx_v1.seed_cx_motivos drop constraint seed_cx_motivos_cor_check;
alter table cx_v1.seed_cx_motivos add constraint seed_cx_motivos_cor_check check (cor = any (array['vermelho','amarelo']));
drop function if exists public.dias_uteis_antes(date, integer);
alter table public.parametros drop column if exists ticket_verde_ativo;
drop table if exists cx_v1.backup_ticket_verde_v1;
