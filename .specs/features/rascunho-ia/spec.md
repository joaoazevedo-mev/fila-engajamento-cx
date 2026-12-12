# Rascunho de mensagem com IA Specification

> Spec retroativo (30/11/2026), no formato da skill `tlc-spec-driven`, a partir do doc "Fila CX: rascunho de mensagem com IA" (26/11), do prompt 9 do Lovable e do teste da migração de 30/11. Sem linha `**Approved**:` porque ninguém aprovou este texto nesse formato. Como foi construído: [`design.md`](design.md).

## Problem Statement

A analista escreve cada mensagem de primeiro contato do zero, e o tempo do CX com engajamento é curto (~4 h por semana). Cada ticket aberto deve chegar com um rascunho de WhatsApp personalizado, que a líder revisa e envia do próprio celular. Nada disso existia no banco: faltavam onde gerar, onde guardar e o dado de progresso por módulo.

## Goals

- [ ] Todo ticket aberto tem um rascunho pronto (ou a indicação de que não há) quando a líder abre a fila de manhã.
- [ ] Medir, por semana, motivo e líder, quanto as líderes editam o rascunho antes de enviar (`texto_sugerido` × `texto_enviado`, desde a `rascunhos_v2_edicao`; `texto` tem os marcadores `[Nome]` e `[Líder]` e não serve para comparar).
- [ ] Nenhum dado de contato (telefone, e-mail, sobrenome) nem o objetivo de negócio chega ao modelo.

## Out of Scope

| Feature | Reason |
| --- | --- |
| Envio automático ao aluno | A líder sempre revisa e envia ([AD-001](../../STATE.md)). |
| Agente que conversa com o aluno | Fica para depois, com dados de uso dos rascunhos. |
| API oficial do WhatsApp | Exige templates aprovados e número da empresa. |
| Modelo próprio ou ajustado | Sem volume nem dados que justifiquem. |
| Nova avaliação às cegas antes de entrar no ar | O sinal de qualidade passa a ser a edição das líderes ([AD-003](../../STATE.md)). |
| Chamar a IA a partir do app | A chave da OpenAI fica só no n8n. |

---

## Assumptions & Open Questions

| Assumption / decision | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Modelo e prompt | `gpt-6-luna`, `reasoning_effort: high`. Desde 03/12 (v4): o planejador em código monta o plano da mensagem, o modelo recebe só o plano e o prompt de voz `evals/prompt_voz_v4.md`, e os guardrails em código conferem o texto. Detalhes em [`rascunho-guardrails/design.md`](../rascunho-guardrails/design.md) | [AD-003](../../STATE.md) e [AD-006](../../STATE.md). A v3.2 (`evals/prompt_v3_2.md`, prompt único) rodou até a v4 ser publicada no n8n, em 03/12, com o OK do João | y |
| Progresso por módulo | Da tabela `lw_progresso_aula`, foto diária de todos os alunos das turmas gravada pelo fluxo "Progresso LW → Supabase" às 4h30; o n8n do rascunho lê de lá e preenche `{{PLATAFORMA}}`. Quando o dado entrar no lake, muda só quem alimenta a tabela | A mesma foto já serve à falta compensada; não depende do Felipe. Mudou em 02/12 (antes: chamada à API da LearnWorlds por ticket) | y |
| "Nova versão" | O n8n consulta pedidos a cada 5 minutos | Senão o pedido só fica pronto no dia seguinte | y |
| Novas tentativas quando a checagem falha | Até 3 tentativas (`REGRAS.TENTATIVAS`), no ciclo seguinte do n8n (5 minutos depois), e cada nova tentativa recebe o texto anterior e o que corrigir; depois da 3ª, fica `reprovado` | Até a v3.2 era 1 nova tentativa, sem dizer o que falhou (confirmado em 02/12). O design aprovado em 03/12 previa a correção na mesma rodada; a implementação ficou no ciclo seguinte ([design](../rascunho-guardrails/design.md#4-correção-com-feedback)) | n |
| Todos os motivos geram rascunho? | Gerar para todos os tickets abertos e anotar os motivos em que a líder sempre reescreve | Nos evals, só um caso ficou "sem rascunho" | n |
| Gerar de novo quando os motivos mudam? | Sim, enquanto nada foi enviado | Depois do envio o rascunho fica como está | n |
| Rascunho da segunda mensagem, na conferência | Fora da primeira versão | O prompt v3.x foi feito para o primeiro contato | n |
| Retenção de `entrada` e `texto` | 12 meses; depois apagar `entrada` e manter só os indicadores | São dados de aluno enviados a um fornecedor externo | n |
| Objetivo de negócio do Form Perfil | Fora da entrada | Cita faturamento; decisão sobre o campo pendente | y |
| Falta ainda não confirmada | A view só escreve "faltou em" com `confirmado = verdadeiro`; com `confirmado = falso` escreve "sem presença registrada até agora em", e a checagem 12 reprova texto que afirme essa falta | Visto no teste de 30/11 (NCL68); corrigido na view e em `checar_rascunho` (migração `checar_rascunho_v2_sem_drop`). Na v4, o planejador marca a falta não confirmada no plano e o guardrail `falta_nao_confirmada` faz o papel da checagem 12 | y |
| Erro da OpenAI no mesmo pedido | Aviso em #alertas-automação a cada rodada com `erro`, no lugar do resumo diário depois de três erros seguidos | O aviso chega na hora e não depende da rotina; implementado em 02/12 e confirmado pelo João em 02/12 | y |
| Motivo em linguagem interna | Rodar os evals com entradas reais antes de ligar para as líderes | O motivo real vem como "risco de entrada: esperou 194 dias até a 1ª aula" | n |

**Open questions:** as linhas com `n` acima. Novas tentativas, aviso de erro e falta não confirmada foram resolvidos em 02/12. Falta rodar os evals com entradas reais (linha "Motivo em linguagem interna").

---

## User Stories

### P1: Rascunho pronto quando a líder abre a fila ⭐ MVP

**User Story**: Como líder de turma, quero encontrar um rascunho pronto em cada ticket aberto, para revisar em vez de escrever do zero.

**Why P1**: É o ganho de tempo que justifica a feature.

**Acceptance Criteria**:

1. WHEN a carga diária termina THEN `criar_pedidos_rascunho` SHALL criar um pedido `pendente` para cada ticket aberto que nunca teve rascunho (ticket com rascunho reprovado ou descartado só ganha outro se a analista pedir).
2. IF o ticket já tem um rascunho ativo (`pendente`, `gerando`, `pronto` ou `erro`) THEN o banco SHALL recusar um segundo.
3. WHEN o n8n pega pedidos com `pegar_pedidos_rascunho` THEN o banco SHALL entregá-los já com status `gerando`.
4. IF um pedido está `gerando` THEN `pegar_pedidos_rascunho` SHALL NOT entregá-lo de novo.
5. WHEN o n8n grava um texto gerado THEN o rascunho SHALL ficar `pronto` com `texto`, `modelo`, `prompt_versao`, `custo_usd` e `latencia_ms`.
6. IF um rascunho `pronto` não tem texto THEN o banco SHALL recusar a gravação.
7. IF o texto continua reprovado nas checagens depois das novas tentativas THEN o n8n SHALL gravar `reprovado` com a lista de problemas em `checagens`.
8. IF a API da OpenAI está fora do ar ou no limite de chamadas THEN o n8n SHALL gravar `erro`, e `pegar_pedidos_rascunho` SHALL entregá-lo de novo no ciclo seguinte enquanto houver menos de 3 tentativas.
9. IF o ticket deixou de estar aberto antes da geração THEN o banco SHALL descartar o pedido.

**Independent Test**: Rodar `criar_pedidos_rascunho()` duas vezes depois da carga: a primeira cria um pedido por ticket aberto e a segunda não cria nenhum.

---

### P1: A entrada do modelo protege o aluno ⭐ MVP

**User Story**: Como dona do processo, quero que o fornecedor externo receba só o necessário, para não expor dados do aluno.

**Why P1**: É condição para mandar dado real à OpenAI.

**Acceptance Criteria**:

1. The `v_rascunho_entrada` SHALL trazer o aluno como `[Nome]` e a líder como `[Líder]`, sem sobrenome, telefone nem e-mail.
2. The `v_rascunho_entrada` SHALL NOT trazer `perfil_objetivo_negocio_12m`.
3. WHEN a próxima mentoria é de um módulo maior que 0 THEN a entrada SHALL trazer "(Módulo N)" depois do tema.
4. WHEN a turma ainda não começou THEN a linha da turma SHALL trazer a data de início ("Turma NCL71, começa em 18/01/2027").
5. IF a presença está vazia ou com `confirmado = falso` THEN a entrada SHALL NOT dizer que o aluno faltou.
6. The `rascunhos.entrada` SHALL guardar o texto exato enviado ao modelo.
7. WHEN o n8n monta a entrada THEN SHALL trocar `{{PLATAFORMA}}` por um resumo de `lw_progresso_aula` e `presencas_mentoria` em faixas (ex.: "Módulo 2 (avaliar) com cerca de metade concluída"), sem número de aulas nem percentual; IF a view não traz o marcador THEN o pedido SHALL virar `erro`.

**Independent Test**: Ler a `v_rascunho_entrada` de um ticket e conferir que não há telefone, e-mail, sobrenome nem objetivo de negócio.

> **Desde a v4 (03/12):** o n8n não lê mais a `v_rascunho_entrada`. Ele lê as tabelas (`tickets`, `sinais_diarios`, `presencas_mentoria`, `lw_progresso_aula`, `alunos_perfil`, `turmas_notion`), e o planejador monta o plano. Os critérios 1, 2, 5 e 6 continuam valendo para o plano: o aluno e a líder vão como `[Nome]` e `[Líder]`, o objetivo de negócio não está em `REGRAS.PERFIL_CAMPOS`, e `rascunhos.entrada` guarda o plano em texto, como o escritor o recebe. Os critérios 3, 4 e 7 descreviam o texto da view; no plano, a turma futura aparece como "a turma começa em …" e o progresso, em faixas, sem número de aulas nem percentual (o guardrail `numeros` bloqueia). A view continua no banco, sem uso pelo fluxo.

---

### P1: Revisar e abrir o WhatsApp com o texto ⭐ MVP

**User Story**: Como líder, quero editar o rascunho e abrir o WhatsApp do aluno com o texto preenchido, para enviar em um toque.

**Why P1**: Sem o envio pelo app, o banco não sabe o que foi mandado e a qualidade não é medida.

**Acceptance Criteria**:

1. WHEN o rascunho mais recente está `pronto` e não foi enviado THEN o painel SHALL mostrar o texto numa caixa editável, com `[Nome]` trocado pelo primeiro nome do aluno e `[Líder]` pelo primeiro nome de quem está logado.
2. WHEN a líder clica em "Abrir WhatsApp" com rascunho pronto THEN o app SHALL abrir `whatsapp_url` com `?text=` e o texto da caixa codificado.
3. WHEN a líder clica em "Abrir WhatsApp" com rascunho pronto THEN o app SHALL chamar `registrar_envio` com o texto da caixa.
4. IF o texto da caixa está vazio THEN o app SHALL desabilitar o botão e mostrar "A mensagem está vazia.".
5. IF o texto da caixa passa de 2000 caracteres THEN o app SHALL desabilitar o botão e mostrar "A mensagem passou de 2.000 caracteres.".
6. IF sobrou `[`, `]` ou `{{` no texto THEN o app SHALL desabilitar o botão e mostrar "Troque o trecho entre colchetes antes de abrir.".
7. WHEN `registrar_envio` recebe o texto THEN o banco SHALL gravar `texto_enviado` sem espaços nas pontas, `enviado_em` e `enviado_por` com o e-mail do JWT.
8. IF o texto enviado está vazio THEN `registrar_envio` SHALL recusar com "A mensagem está vazia.".
9. IF o texto enviado passa de 2000 caracteres THEN `registrar_envio` SHALL recusar com "A mensagem passou de 2.000 caracteres.".
10. IF o rascunho foi descartado, não está pronto ou o ticket foi fechado THEN `registrar_envio` SHALL recusar.
11. IF o rascunho mais recente está `reprovado` ou `erro`, ou não existe THEN o painel SHALL mostrar "Sem mensagem sugerida para este ticket. Escreva direto no WhatsApp." e o botão "Gerar mensagem".
12. The app SHALL NOT registrar o contato automaticamente ao abrir o WhatsApp.
13. WHEN a líder clica em "Abrir WhatsApp" pela primeira vez THEN o app SHALL mandar a `registrar_envio` também o texto sugerido (o valor inicial da caixa, com os marcadores trocados).
14. WHEN `registrar_envio` recebe o texto sugerido THEN o banco SHALL gravar `texto_sugerido` e calcular `editado`, ignorando espaços e quebras de linha nas pontas. IF o texto sugerido não vem THEN `editado` SHALL ficar nulo, ou mantém o valor de uma chamada anterior.

**Independent Test**: Abrir um ticket com rascunho pronto, editar uma palavra e clicar em "Abrir WhatsApp": a conversa abre com o texto editado e `texto_enviado` fica igual a ele.

---

### P2: Pedir outra versão

**User Story**: Como líder, quero pedir outra versão quando o rascunho não serve, sem gerar custo em loop.

**Why P2**: A líder pode sempre escrever do zero; a nova versão poupa tempo.

**Acceptance Criteria**:

1. WHEN a líder pede outra versão THEN `pedir_rascunho` SHALL descartar o rascunho atual e criar um `pendente` com a versão seguinte.
2. IF já há um rascunho `pendente` ou `gerando` no ticket THEN `pedir_rascunho` SHALL recusar com "Já tem um rascunho sendo gerado para este ticket. Aguarde alguns minutos.".
3. IF o ticket já teve 3 pedidos no dia THEN `pedir_rascunho` SHALL recusar com "Limite de 3 novas versões por dia para este ticket.".
4. IF o ticket não está aberto THEN `pedir_rascunho` SHALL recusar.
5. IF a mensagem do ticket já foi enviada pelo app THEN `pedir_rascunho` SHALL recusar com "A mensagem deste ticket já foi enviada pelo app.".
6. WHILE o rascunho mais recente está `pendente` ou `gerando` the app SHALL refazer a consulta a cada 10 segundos.

**Independent Test**: Pedir a quarta versão no mesmo dia e receber a mensagem de limite.

---

### P1: Só a equipe vê e pede rascunhos ⭐ MVP

**User Story**: Como dona do processo, quero que rascunhos sigam a mesma regra de acesso dos tickets.

**Why P1**: Rascunhos têm dado de aluno.

**Acceptance Criteria**:

1. WHEN uma analista ativa da equipe lê `rascunhos` THEN o banco SHALL devolver os rascunhos.
2. The banco SHALL recusar `insert`, `update` e `delete` direto em `rascunhos` pelo app.
3. IF uma analista tenta ler a `v_rascunho_entrada` ou chamar `criar_pedidos_rascunho` ou `pegar_pedidos_rascunho` THEN o banco SHALL recusar.
4. IF o e-mail logado não está na equipe, ou não há login THEN o banco SHALL recusar leitura de `rascunhos` e as chamadas às funções.

**Independent Test**: Uma conta @mevbrasil.com fora da equipe chama `pedir_rascunho` e recebe "Acesso restrito à equipe de CX.".

---

### P3: Medir a qualidade em produção

**User Story**: Como dona do processo, quero ver por semana quanto as líderes editam os rascunhos, para saber o que mudar no prompt.

**Why P3**: Os dados já ficam gravados; os indicadores podem vir depois.

**Acceptance Criteria**:

1. The relatório semanal SHALL mostrar, por motivo e por líder, o % de rascunhos enviados sem edição.
2. The relatório semanal SHALL mostrar o % de caracteres alterados (distância de edição ÷ tamanho do rascunho).
3. The relatório semanal SHALL mostrar o % de contatos registrados sem envio pelo app, a média de versões por ticket, o % de reprovados e o custo por dia.

**Independent Test**: Com uma semana de uso, o relatório mostra os indicadores de uma líder.

---

## Edge Cases

- IF o telefone do aluno está a confirmar THEN o painel SHALL oferecer "Copiar mensagem" no lugar do WhatsApp.
- IF algum pedido termina a rodada como `erro` THEN o n8n SHALL avisar em #alertas-automação, com o motivo de até 5 pedidos. (O doc de 26/11 previa o resumo diário da rotina depois de três erros seguidos; ver "Erro da OpenAI no mesmo pedido" em Assumptions.)

---

## Requirement Traceability

| Requirement ID | Story | Phase | Status |
| --- | --- | --- | --- |
| RASC-01 | P1: Rascunho pronto, critérios 1 a 4, 6 e 9 | Banco (`rascunhos_v1.sql`) | Implementing |
| RASC-02 | P1: Rascunho pronto, critérios 5, 7 e 8 | n8n (`src/n8n/rascunho/`) | Implementing |
| RASC-03 | P1: Entrada protege o aluno, critérios 1 a 4, 6 e 7 | n8n (`planejador.js`, desde a v4; antes, `v_rascunho_entrada`) | Implementing |
| RASC-04 | P1: Entrada protege o aluno, critério 5 | n8n (`planejador.js` e `guardrails.js`, desde a v4; antes, `v_rascunho_entrada` e `checar_rascunho`) | Implementing |
| RASC-05 | P1: Revisar e abrir o WhatsApp, critérios 1 a 6, 11 e 12 | App (prompt 9) | Implementing |
| RASC-06 | P1: Revisar e abrir o WhatsApp, critérios 7 a 10 | Banco (`registrar_envio`) | Implementing |
| RASC-07 | P2: Pedir outra versão, critérios 1 a 5 | Banco (`pedir_rascunho`) | Implementing |
| RASC-08 | P2: Pedir outra versão, critério 6 | App (prompt 9) | Implementing |
| RASC-09 | P1: Só a equipe | Banco (RLS e grants) | Implementing |
| RASC-10 | P3: Qualidade em produção | Relatório | Pending |
| RASC-11 | P1: Revisar e abrir o WhatsApp, critério 13 | App (prompt 10) | Pending |
| RASC-12 | P1: Revisar e abrir o WhatsApp, critério 14 | Banco (`rascunhos_v2_edicao.sql`) | Implementing |

**Coverage:** 12 requisitos. A migração `rascunhos_v1` passou em 28 de 28 casos em 30/11, numa transação desfeita, e foi aplicada pelo Felipe em 30/11, junto com `checar_rascunho`. O fluxo do n8n está ativo desde 02/12: passou no dry-run com o caso D3 (406 caracteres, checagens vazias, US$ 0,0005), e gerou os primeiros rascunhos de tickets reais em 03/12, com a v3.2. A v4 entrou no ar em 03/12 (dry-runs no caso D3: um `pronto` e um bloqueado por `link_faltando`); o primeiro texto real dela sai com a carga de 04/12. O prompt 9 está no app: o painel usa `pedir_rascunho` e `registrar_envio`, e os primeiros envios reais saíram em 04/12. A migração `rascunhos_v2_edicao` (RASC-12) passou em 11 de 11 casos num Postgres local em 04/12 e ainda não foi aplicada. Mapa dos casos de teste por requisito: [`design.md`](design.md#testes-da-migração).

---

## Sources

- Doc "Fila CX: rascunho de mensagem com IA" (Claude Docs, 26/11/2026) - objetivo, fluxo, tabela, funções, qualidade e decisões em aberto.
- [`src/supabase/rascunhos_v1.sql`](../../../src/supabase/rascunhos_v1.sql) e [`rascunhos_v1_resultado.md`](../../../src/supabase/rascunhos_v1_resultado.md) - implementação e teste de 30/11.
- [`docs/lovable/prompts-fase2.md`](../../../docs/lovable/prompts-fase2.md) - prompt 9, com os textos exatos do painel.
- [`evals/`](../../../evals/) - prompts (v3.2 e voz v4), casos, checagens e juiz usados na avaliação.
- [`rascunho-guardrails/design.md`](../rascunho-guardrails/design.md) - planejador, voz, guardrails e resultados de 03/12.
- [AD-001](../../STATE.md), [AD-003](../../STATE.md), [AD-005](../../STATE.md) e [AD-006](../../STATE.md).

---

## Success Criteria

- [ ] Uma líder usa os rascunhos por uma semana antes de abrir para todas, e os indicadores de qualidade são conferidos com a Carol.
- [ ] Nenhum rascunho enviado ao modelo contém telefone, e-mail ou sobrenome de aluno.
