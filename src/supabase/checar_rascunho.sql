-- checar_rascunho: checagens automáticas do rascunho, como estão em produção.
--
-- Cópia lida do banco em 02/12/2026 (pg_get_functiondef). Veio das migrações
-- checar_rascunho_v1 e checar_rascunho_v2_sem_drop, aplicadas pelo Felipe em 30/11.
-- É REFERÊNCIA para revisão em PR, não uma migração: mudança nas regras sai numa
-- migração nova, e este arquivo é atualizado junto.
--
-- Sem uso em produção desde 03/12 (v4: guardrails.js no n8n). Removida do banco por
-- remover_rascunho_v3.sql; este arquivo fica porque evals/gerar_v3.py reproduz estas regras.
--
-- O n8n chama por RPC: checar_rascunho(p_texto, p_entrada). Devolve a lista de
-- problemas em jsonb; [] = passou. Regras explicadas em
-- .specs/features/rascunho-ia/design.md, seção "Checagens automáticas".

CREATE OR REPLACE FUNCTION public.checar_rascunho(p_texto text, p_entrada text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  t    text := coalesce(p_texto, '');
  link constant text := 'https://aulas.mevbrasil.com.br/';
  p    text[] := '{}';
begin
  if char_length(t) > 500 then p := array_append(p, format('%s caracteres (máx. 500)', char_length(t))); end if;
  if (char_length(t) - char_length(replace(t, link, ''))) / char_length(link) > 1 then p := array_append(p, 'link mais de 1 vez'); end if;
  if t ~* '\y(te mand|vou te mandar|te envi|posso (te )?mandar|posso (te )?enviar|mando a grava|envio a grava)' then p := array_append(p, 'promete enviar a gravação'); end if;
  if t ~* '\y(chamada|videochamada|ligação|ligar|call|\d+\s*minutos)\y' then p := array_append(p, 'sugere chamada ou ''X minutos'''); end if;
  if t ~* '\y(você não assistiu|não assistiu|não viu)\y' then p := array_append(p, 'afirma que não assistiu'); end if;
  if t ~* 'ver(mos)? junto o que priorizar' then p := array_append(p, '''ver junto o que priorizar'''); end if;
  if t ~* '\y(vermelho|amarelo|verde|fila|ticket|sistema|monitor\w*|desengajad\w*|status|pagamento|multa|cancelament\w*|atras\w*|boleto\w*|cobran\w*|mensalidade\w*|parcela\w*)\y' then p := array_append(p, 'cita termo interno/proibido'); end if;
  if t ~ '(?<!mentoria )\y(Como (avaliar|prescrever|acompanhar|precificar)|Técnicas de Mudança|Venda de PA|Precificação de PA|Produto de Plano de Acompanhamento|Precificação e Avaliação de consulta)\y' then p := array_append(p, 'título da mentoria solto (sem ''a mentoria'')'); end if;
  if t ~* '\yvista\y' then p := array_append(p, 'usa ''vista'' (preferir ''assistida'')'); end if;
  if left(regexp_replace(t, '^\s+', ''), 10) <> 'Oi, [Nome]' then p := array_append(p, 'não começa com ''Oi, [Nome]'''); end if;
  if t ~* '(R\$\s*\d|\y\d+([.,]\d+)?\s*(mil|k)\s*(reais|por mês|/mês)|\yreais\y)' then p := array_append(p, 'cita valor em dinheiro'); end if;
  if position('sem presença registrada até agora' in coalesce(p_entrada, '')) > 0
     and t ~* '\y(faltou (à|a|na)\y|sua falta\y|sua ausência\y|(?<!se )(?<!caso )você não (participou|compareceu|esteve presente|conseguiu participar|pôde participar)\y)'
  then p := array_append(p, 'afirma falta ainda não confirmada'); end if;
  return to_jsonb(p);
end $function$;

-- Versão de um argumento, mantida por compatibilidade.
CREATE OR REPLACE FUNCTION public.checar_rascunho(p_texto text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select public.checar_rascunho(p_texto, null::text);
$function$;
