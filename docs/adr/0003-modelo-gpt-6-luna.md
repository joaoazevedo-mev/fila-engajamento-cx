# 0003. Modelo de produção: `gpt-6-luna` com prompt v3.1

- **Status:** Aceito
- **Data:** 2026-11-26
- **Quem decidiu:** João, com avaliação da Carol

## Contexto

A empresa disponibilizou uma chave da API da OpenAI para o projeto (não da Anthropic). Os evals do prompt v3 rodaram com `gpt-6-luna` e `gpt-6.2-sol`. Na avaliação às cegas da Carol, as notas empataram (6 "Certo" cada). A maior parte das críticas valia para os dois modelos e apontava para o prompt: fechamento com prazo, ligar à próxima mentoria, onboarding.

## Decisão

Produção com `gpt-6-luna`, `reasoning_effort: "high"`, e o prompt [`evals/prompt_v3_1.md`](../../evals/prompt_v3_1.md), que corrige as críticas ao prompt.

## Consequências

- Custo baixo: na primeira rodada, cerca de US$ 0,00035 e 4,6 s por mensagem, com esforço padrão. O esforço high custa mais. **A CONFIRMAR** o custo em produção.
- A v3.1 não passou por nova avaliação às cegas. O sinal de qualidade passa a ser quanto as líderes editam o rascunho.
- `evals/gerar_v3.py` aceita OpenAI e Anthropic, então dá para comparar outro modelo sem reescrever o script.
- Cada rascunho grava `modelo` e `prompt_versao`, para comparar antes e depois de uma troca.

## Alternativas consideradas

- **`gpt-6.2-sol`:** a Carol preferiu em 5 casos contra 2 (6 "tanto faz", 3 "nenhuma"), mas com a mesma nota e um "inaceitável" a mais. Como as críticas apontavam para o prompt, a troca de modelo não resolveria.
- **Claude Haiku ou Sonnet:** era o plano antes da chave da OpenAI chegar.
