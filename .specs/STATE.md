# STATE

Memória do projeto no formato da skill [`tlc-spec-driven`](README.md#a-skill): decisões que valem para todas as features e o ponto de parada da última sessão. O texto completo de cada decisão, com contexto e alternativas, está no ADR citado.

## Decisions

### AD-001
- **Decision**: A IA só escreve o rascunho; a analista ou líder revisa e envia pelo WhatsApp dela.
- **Reason**: Ter uma primeira versão em uso sem integração com a Meta e sem risco de mensagem errada chegar ao aluno sem revisão.
- **Trade-off**: O app não sabe se a mensagem foi enviada (`enviado_em` = WhatsApp aberto com o texto). Agente, API oficial do WhatsApp e modelo próprio ficam para depois.
- **Scope**: rascunho-ia, fila-dados-reais
- **Date**: 2026-11-25
- **Status**: active
- **ADR**: [0001](../docs/adr/0001-ia-rascunha-lider-envia.md)

### AD-002
- **Decision**: Só quem está ativo na tabela `equipe` (analista ou admin) acessa os dados, e o app grava só por funções RPC `security definer`; `service_role` fica só no n8n e no pipeline.
- **Reason**: O app fala com o Supabase direto do navegador; com gravação direta, qualquer pessoa logada poderia gravar outro autor ou mudar cor e prazo.
- **Trade-off**: Toda ação nova do app exige uma função no banco, com migration e revisão. Toda migration precisa de `revoke` explícito para `anon` e `authenticated`.
- **Scope**: todas as features; banco, app e n8n
- **Date**: 2026-11-17
- **Status**: active
- **ADR**: [0002](../docs/adr/0002-gravacao-so-por-rpc.md)

### AD-003
- **Decision**: O rascunho em produção usa `gpt-6-luna` com `reasoning_effort: high` e o prompt `evals/prompt_v3_1.md`.
- **Note**: O prompt mudou para a v3.2 (03/12) e depois para o prompt de voz v4 com planejador e guardrails (AD-006). O modelo continua o mesmo.
- **Reason**: A chave disponível é da OpenAI; na avaliação às cegas, Luna e Sol empataram, e as críticas apontavam para o prompt, corrigido na v3.1.
- **Trade-off**: A v3.1 não passou por nova avaliação às cegas; a qualidade passa a ser medida pela edição das líderes.
- **Scope**: rascunho-ia, evals
- **Date**: 2026-11-26
- **Status**: active
- **ADR**: [0003](../docs/adr/0003-modelo-gpt-6-luna.md)

### AD-004
- **Decision**: A inatividade do aluno é medida por um retrato diário do progresso na LearnWorlds (último dia em que `time_on_course` ou `completed_units` mudou).
- **Reason**: A API não informa a data em que cada aula foi vista, e `last_login` subestima a atividade.
- **Trade-off**: Não há histórico antes do primeiro retrato, e um dia sem carga é um dia sem informação.
- **Scope**: pipeline de dados; todos os motivos de inatividade
- **Date**: 2026-11-24
- **Status**: active
- **ADR**: [0004](../docs/adr/0004-inatividade-por-snapshot-diario.md)

### AD-005
- **Decision**: O n8n gera os rascunhos em lote depois da carga diária; a entrada do modelo é montada numa view do banco e a tabela `rascunhos` é a fila de pedidos.
- **Reason**: O rascunho fica pronto quando a líder abre a fila, e dá para conferir no banco o texto exato que o modelo recebeu.
- **Trade-off**: Mudar o formato da entrada é uma migration; o n8n precisa consultar pedidos a cada poucos minutos para atender "Nova versão".
- **Scope**: rascunho-ia; banco e n8n
- **Date**: 2026-11-26
- **Status**: active
- **ADR**: [0005](../docs/adr/0005-rascunho-gerado-em-lote.md)
- **Note**: Desde 03/12, a entrada do modelo é montada pelo planejador no n8n, não na view (AD-006).

### AD-006
- **Decision**: O rascunho é gerado em camadas: planejador em código monta o plano a partir das tabelas, o modelo escreve só a partir do plano com um prompt curto de voz (`evals/prompt_voz_v4.md`), e guardrails em código conferem o texto, com até 3 tentativas que recebem o que falhou.
- **Reason**: Metade das 33 regras do prompt v3.2 eram decisões sobre dados, aplicadas pelo modelo; no eval com juiz de 03/12, a v3.2 teve 15 de 22 reprovadas, e a v4 nenhuma em 22 (2 em 26 com os casos novos).
- **Trade-off**: As regras de leitura saem da view do banco para o n8n; uma mudança de schema exige mudar o planejador. A correção no ciclo seguinte acrescenta até 10 minutos nos casos reprovados.
- **Scope**: rascunho-ia, rascunho-guardrails, evals; n8n
- **Date**: 2026-12-03
- **Status**: active
- **ADR**: [0006](../docs/adr/0006-planejador-voz-guardrails.md)

## Handoff
