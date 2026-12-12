# Decisões de arquitetura (ADRs)

Um ADR registra uma decisão que muda a arquitetura ou que é difícil de desfazer: o contexto, o que foi decidido e o que muda por causa disso. Serve para quem chegar depois não refazer a mesma discussão.

**Quando escrever um:** troca de modelo ou de fornecedor, mudança em quem pode gravar o quê, nova fonte de dados, algo que outra pessoa provavelmente perguntaria "por que foi assim?".

**Como:** copie [`template.md`](template.md) com o próximo número. Um ADR aceito não é editado. Se a decisão mudar, escreva outro e marque o antigo como "Substituído por NNNN".

Os ADRs 0001 a 0005 foram escritos em 30/11/2026, a partir de decisões já tomadas entre 16 e 26/11. O 0006 é de 03/12/2026. Cada um tem um resumo em [`.specs/STATE.md`](../../.specs/STATE.md) (AD-001 a AD-006), que é onde a skill `tlc-spec-driven` lê as decisões.

| # | Decisão | Status |
|---|---|---|
| [0001](0001-ia-rascunha-lider-envia.md) | A IA rascunha, a líder revisa e envia | Aceito |
| [0002](0002-gravacao-so-por-rpc.md) | Acesso só da equipe e gravação só por RPC | Aceito |
| [0003](0003-modelo-gpt-6-luna.md) | Modelo de produção: `gpt-6-luna` com prompt v3.1 | Aceito |
| [0004](0004-inatividade-por-snapshot-diario.md) | Inatividade medida por retrato diário da LearnWorlds | Aceito |
| [0005](0005-rascunho-gerado-em-lote.md) | Rascunho gerado em lote no n8n, com a entrada montada no banco | Aceito; a entrada montada no banco foi substituída pelo 0006 |
| [0006](0006-planejador-voz-guardrails.md) | Rascunho em camadas: planejador em código, prompt de voz e guardrails | Aceito |
