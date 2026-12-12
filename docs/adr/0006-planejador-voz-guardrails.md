# 0006. Rascunho em camadas: planejador em código, prompt de voz e guardrails

- **Status:** Aceito
- **Data:** 2026-12-03
- **Quem decidiu:** João

## Contexto

O prompt v3.2 tinha 33 regras, e quase metade eram decisões que saem direto dos dados: qual é o pedido principal, que data citar, se leva link, se usa o formulário. O modelo aplicava essas regras e errava às vezes, e o erro só aparecia rodando o eval. Cada regra nova podia quebrar as antigas, e o prompt ficava preso ao `gpt-6-luna`.

No eval com juiz de 03/12, a v3.2 teve 15 de 22 mensagens reprovadas; em 10 delas, a mensagem soava como cobrança.

## Decisão

- Um **planejador** em código (`src/n8n/rascunho/planejador.js`, regras em `regras.js`) lê os fatos das tabelas e monta o plano da mensagem: tipo de pedido, complemento, prazo, datas e mentorias que podem ser citadas, link, campos do perfil.
- O **escritor** (LLM) recebe só o plano em texto e um prompt curto de voz (`evals/prompt_voz_v4.md`). O modelo continua `gpt-6-luna` com esforço high ([0003](0003-modelo-gpt-6-luna.md)); `provedores.js` deixa a troca para a Anthropic numa configuração.
- **Guardrails** em código (`guardrails.js`) conferem o texto contra regras fixas e contra o plano. O que bloqueia volta ao escritor no ciclo seguinte, com o texto anterior e o que corrigir, até 3 tentativas. O que é ressalva vai para a líder. (O design aprovado previa a correção na mesma rodada; a mudança para o ciclo seguinte ainda espera o OK do João no design.)
- O **juiz** (LLM, outro modelo) roda só no eval e só anota, até ser calibrado com a Carol.
- Os mesmos arquivos JS rodam no n8n e no eval.

Detalhes, números e decisões em aberto: [`.specs/features/rascunho-guardrails/design.md`](../../.specs/features/rascunho-guardrails/design.md).

## Consequências

- Mudar uma regra de negócio é editar `regras.js` ou `planejador.js` e o teste unitário, sem mexer no prompt nem rodar o eval inteiro.
- O modelo não consegue citar data ou mentoria que não recebeu, e o guardrail confere isso.
- A entrada do modelo deixa de ser montada no banco: o n8n lê `tickets`, `sinais_diarios`, `presencas_mentoria`, `lw_progresso_aula`, `alunos_perfil` e `turmas_notion` direto. Isso substitui, nesse ponto, o [ADR 0005](0005-rascunho-gerado-em-lote.md); o resto dele (geração em lote, `rascunhos` como fila de pedidos) continua valendo. A `v_rascunho_entrada` e a `checar_rascunho` ficam no banco sem uso até o Felipe decidir.
- As regras de leitura que estavam na view (por exemplo, falta confirmada × "sem presença registrada") agora estão no planejador, e uma mudança de schema exige mudar o n8n.
- `rascunhos.entrada` guarda o plano em texto, não o JSON; uma coluna `plano jsonb` fica para depois.
- Uma mensagem reprovada pelo guardrail pode levar até 10 minutos a mais para ficar pronta.

## Alternativas consideradas

- **Continuar com um prompt único e mais regras:** cada versão nova precisava de eval completo, e as regras de dado continuavam probabilísticas.
- **Corrigir na mesma rodada:** exigiria repetir o nó do modelo ou um sub-workflow no n8n; na rodada seguinte, o banco já devolve o texto e as checagens.
- **Juiz bloqueando desde já:** sem calibração com a Carol, seria automatizar uma opinião.
