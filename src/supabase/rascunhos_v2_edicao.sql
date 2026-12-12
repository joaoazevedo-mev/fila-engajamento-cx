-- =====================================================================
-- Rascunhos v2: medir se a líder editou a mensagem sugerida
--
-- Problema: `texto` guarda o rascunho com os marcadores [Nome] e [Líder], e
-- `texto_enviado` guarda o texto com os nomes já trocados pelo app. Comparar
-- os dois marca toda mensagem enviada como "editada".
--
-- Solução: o app passa a mandar também o texto sugerido, já com os marcadores
-- trocados, do jeito que apareceu na caixa antes de qualquer edição. O banco
-- guarda esse texto em `texto_sugerido` e calcula `editado`.
--
-- O que muda:
--   - rascunhos ganha `texto_sugerido` (text) e `editado` (boolean, calculado).
--   - registrar_envio ganha o 3º parâmetro p_texto_sugerido, opcional.
--     Chamadas com 2 parâmetros (app atual) continuam funcionando e deixam
--     `editado` nulo, ou seja, "não sabemos". Nunca vira falso positivo.
--
-- O que NÃO muda: tickets, v_fila, as funções do n8n, a policy de leitura
-- e as mensagens de erro de registrar_envio.
-- Para desfazer: rascunhos_v2_edicao_reverter.sql
--
-- Limite conhecido: `editado` compara só o texto no clique de "Abrir WhatsApp".
-- Não conta quantas vezes a líder editou nem o que ela mudou dentro do WhatsApp.
-- =====================================================================


-- 1. COLUNAS -----------------------------------------------------------

alter table public.rascunhos
  add column texto_sugerido text,
  -- Ignora espaços, tabs e quebras de linha nas pontas e troca \r\n por \n,
  -- para não marcar como editado um texto que só mudou de quebra de linha.
  add column editado boolean generated always as (
    case
      when texto_enviado is null or texto_sugerido is null then null
      else btrim(replace(texto_enviado,  E'\r\n', E'\n'), E' \t\r\n')
        <> btrim(replace(texto_sugerido, E'\r\n', E'\n'), E' \t\r\n')
    end
  ) stored,
  add constraint rascunhos_sugerido_so_com_envio
    check (texto_sugerido is null or enviado_em is not null);

comment on column public.rascunhos.texto_sugerido is
  'Texto que o app mostrou na caixa antes de qualquer edição, com [Nome] e [Líder] já trocados. Gravado por registrar_envio.';
comment on column public.rascunhos.editado is
  'true se texto_enviado é diferente de texto_sugerido no clique de "Abrir WhatsApp". Nulo se o app não mandou o texto sugerido.';


-- 2. FUNÇÃO ------------------------------------------------------------
-- O parâmetro novo muda a assinatura, então a função antiga sai e a nova entra
-- na mesma transação. Com o default, o PostgREST aceita a chamada antiga
-- ({ p_rascunho_id, p_texto }) e a nova ({ ..., p_texto_sugerido }).

drop function public.registrar_envio(bigint, text);

-- Grava o texto final quando a analista clica em "Abrir WhatsApp".
-- Pode ser chamada mais de uma vez: fica o último texto. Se uma chamada vier
-- sem p_texto_sugerido, mantém o que já estava gravado.
create function public.registrar_envio(
  p_rascunho_id     bigint,
  p_texto           text,
  p_texto_sugerido  text default null
)
returns public.rascunhos
language plpgsql
security definer
set search_path = ''
as $$
declare
  quem text := public.email_atual();
  txt  text := nullif(trim(coalesce(p_texto, '')), '');
  sug  text := nullif(trim(coalesce(p_texto_sugerido, '')), '');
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
  -- Folga sobre 2000: o texto sugerido não passa pela validação do botão.
  if length(sug) > 4000 then
    raise exception 'O texto sugerido passou de 4.000 caracteres.';
  end if;

  update public.rascunhos x
     set texto_enviado  = txt,
         texto_sugerido = coalesce(sug, x.texto_sugerido),
         enviado_em     = now(),
         enviado_por    = quem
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

revoke all on function public.registrar_envio(bigint, text, text) from public, anon;
grant execute on function public.registrar_envio(bigint, text, text) to authenticated, service_role;

-- PostgREST: recarrega o schema para enxergar a assinatura nova.
notify pgrst, 'reload schema';
