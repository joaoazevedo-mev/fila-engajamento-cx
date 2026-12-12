# Changelog

## 2026-12-10
- Rotina diária documentada: `docs/rotina-diaria-claude.md` explica a tarefa agendada do Claude que faz a carga das 05:41 (etapas, pré-requisitos, como recriar em outra conta, passagem de bastão, o que fazer com dia `bloqueada`). Prompt em produção versionado em `src/claude/rotina-diaria-prompt.txt`. README e arquitetura apontam para o novo doc no lugar do "A CONFIRMAR" do pipeline. Só documentação; nada muda no Supabase nem na tarefa.

## 2026-12-06
- Ticket verde: a teoria do módulo conta só vídeo (`src/supabase/ticket_verde_v1_2.sql`, aplicada em 06/12 com a chave ainda desligada). PDF e e-book saem da conta. Reverter em `ticket_verde_v1_2_reverter.sql`. Teste em `ticket_verde_v1_resultado.md`: mesmo número de verdes de 07 a 11/12; muda só o total de aulas no texto do motivo.
- Rascunho: o planejador conta só vídeo na teoria do módulo (`REGRAS.TEORIA_UNIDADE_TIPO`), igual ao ticket. `workflow-rascunho.ts` regerado e importado no n8n em 07/12.
- `docs/regras-v1.md`: regra do verde com só vídeo.
- Título da mentoria padronizado: migração `tema_mentoria_v1`, aplicada no Supabase em 06/12. O `tema` (em `presencas_mentoria`, `sinais_diarios.proxima_mentoria_tema` e `v_card_fila`) vem da nova coluna `seed_cx_mentoria_tipo_modulo.tema_curto` pela função `cx_v1.tema_mentoria(tipo)`, no lugar do `replace` do texto do Notion que estava copiado em `atualizar_presencas`, `carregar_dia` e `v_card_fila`. Mudanças visíveis: "Abertura" → "Encontro de Abertura" e "Acompanhar" → "Como acompanhar" (o título que os evals v4 e `TITULOS_MENTORIA` já usam; antes, o guardrail não reconhecia a mentoria do módulo 4). Título curto, sem o número do módulo, porque o planejador escreve "a mentoria " + tema. Tipo fora da seed continua com o nome do Notion. Dados já gravados corrigidos na migração. Não muda cor, motivos nem tickets. Reverter em `tema_mentoria_v1_reverter.sql`.
- Guardrails: "Como se conectar" e "Como desenvolver o raciocínio" (módulos 8 e 9) entram em `TITULOS_MENTORIA`, com teste novo (45 de 45). `workflow-rascunho.ts` regerado e importado no n8n em 07/12, junto com o #13.

## 2026-12-04 (2)
- Medir edição do rascunho: migração `rascunhos_v2_edicao` (coluna `texto_sugerido`, coluna calculada `editado` e 3º parâmetro opcional em `registrar_envio`), com reverso e testes (11 de 11 num Postgres local). `texto` guarda `[Nome]` e `[Líder]`, então comparar com `texto_enviado` marcava todo envio como editado. Ainda não aplicada.
- Prompt 10 do Lovable: o app manda o texto sugerido junto com o envio.
- Spec (RASC-11 e RASC-12) e design do rascunho atualizados, com a consulta do indicador.

## 2026-12-04
- Ticket verde preventivo de mentoria (`src/supabase/ticket_verde_v1.sql`), aplicado no Supabase em 04/12 com a chave `parametros.ticket_verde_ativo` **desligada**. Motivo `conteudo_pendente`: mentoria do módulo N em até 3 dias úteis com teoria do módulo pendente (concluída = `completed` ou ≥ 90%), só para quem não tem vermelho nem amarelo (cascata). Prazo: 1 dia útil antes da mentoria. Janela vencida sem contato fecha como `preventivo_expirou` (novo motivo de fechamento). Sem a foto do progresso de hoje, o verde não é calculado e sai alerta. Reverter em `ticket_verde_v1_reverter.sql` (usa o backup das funções salvo pela migração). Testes em `ticket_verde_v1_resultado.md`.
- `ticket_verde_v1_1.sql` (aplicado em 04/12): o verde não abre se houver recesso entre o dia e a mentoria. Hoje não muda nada (a próxima mentoria depois do recesso é em 12/01). Reverter em `ticket_verde_v1_1_reverter.sql`.
- Rascunho: o planejador trata `conteudo_pendente` como preventivo mesmo com a mentoria a mais de 3 dias corridos, e conta aula de teoria com percentual ≥ 90 como concluída (`REGRAS.TEORIA_CONCLUIDA_PCT`). O nó de progresso passa a ler `percentual`. `workflow-rascunho.ts` regerado e importado no n8n em 04/12 (dry-run OK).
- `roda-teste.py` usa Node quando não há `osascript` (fora do Mac).
- `docs/regras-v1.md` e `docs/arquitetura.md`: regra do verde.

## 2026-12-03 (2)
- Rascunho v4, em produção no n8n desde 03/12: planejador em código (`src/n8n/rascunho/planejador.js` e `regras.js`), prompt curto de voz (`evals/prompt_voz_v4.md`) e guardrails em código (`guardrails.js`) no lugar do prompt único v3.2 e de `checar_rascunho`. Texto bloqueado volta no ciclo seguinte com o que corrigir, até 3 tentativas. [ADR 0006](docs/adr/0006-planejador-voz-guardrails.md) e [design](.specs/features/rascunho-guardrails/design.md).
- Evals v4: `casos_v4.json` (26 casos, com N1 a N4 do Encontro de Abertura), `gerar_v4.py` com os mesmos JS do n8n, juiz LLM (`juiz_v4.py`, `prompt_juiz_v1.md`). Resultados em `evals/README.md`.
- `build.py` lê a versão do prompt de `rascunho.js` e falha se um nó Code chamar função não definida.
- Spec do rascunho, arquitetura, STATE (AD-006) e README do n8n atualizados para a v4.

## 2026-12-03
- Prompt da mensagem v3.2 (`evals/prompt_v3_2.md`), em produção no fluxo de rascunho desde 03/12. Onboarding não concluído vira o pedido principal, com regras conforme o Encontro de Abertura (em até 3 dias, mais longe, já passou com ou sem falta). A mensagem faz um pedido principal e cita a próxima mentoria só no motivo preventivo e no onboarding com a Abertura em até 3 dias. A líder se apresenta como "líder da turma" e o texto evita palavras com gênero.
- Evals: casos O1 a O5 e P1 em `casos_v3.json`; resultado da v3.2 em `evals/README.md`.
- `src/n8n/rascunho/`: fonte, teste e fluxo apontam para a v3.2.

## 2026-12-02 (3)
- `src/n8n/README.md`: o fluxo de presença aponta para a fonte no repositório `mevclinic-student-platform` (`onboarding/tools/n8n/`), conferida contra o que roda no n8n.

## 2026-12-02 (2)
- Evals: `gerar_v3.py` passa a ter as mesmas 12 checagens de produção (termos novos nas regras 7 e 8, valor em dinheiro e falta ainda não confirmada). Conferido contra `checar_rascunho` em 32 textos; nenhuma das 96 mensagens já geradas muda de resultado.

## 2026-12-02
- Rascunho com IA: a linha "Plataforma" da entrada vem de `lw_progresso_aula` (foto diária), não de uma chamada à API da LearnWorlds por ticket. Spec e design atualizados: novas tentativas, falta não confirmada, aviso de erro no Slack e as 12 checagens.
- Fonte e testes dos fluxos do n8n de progresso da LearnWorlds e de rascunho em `src/n8n/`.
- Cópia da função `checar_rascunho` de produção em `src/supabase/checar_rascunho.sql`.

## 2026-11-30
- Documentação do sistema: arquitetura, ADRs 0001 a 0005, integração com a LearnWorlds e prompts do Lovable em `docs/`.
- `.specs/` no formato da skill `tlc-spec-driven`: `STATE.md` (AD-001 a AD-005) e specs retroativos de controle de acesso, fila com dados reais e rascunho com IA (com `design.md`).
- SQL do controle de acesso e da migração `rascunhos_v1` (com testes e resultado de 30/11) em `src/supabase/`.
- Evals do prompt da mensagem (v3 e v3.1) em `evals/`.
- README: seção "Como rodar" e nova estrutura de pastas.

## 2026-11-16
- README inicial (seções 1 a 3, indicadores, arquitetura, falhas conhecidas) e estrutura de pastas.
