# Workflows do n8n

Os workflows rodam no n8n da Railway , no projeto pessoal de quem os criou. O n8n de produção é o que roda; esta pasta guarda a fonte, para revisar mudanças em PR e recriar um workflow apagado.

## Workflows

| Fonte | Workflow no n8n | O que faz | Gatilho |
|---|---|---|---|
| [`progresso-lw/`](progresso-lw/) | "Progresso LW → Supabase (diário)", `ID_WORKFLOW_PROGRESSO` | Grava a foto do progresso por aula de cada aluno das turmas em `public.lw_progresso_aula`. Avisa em #alertas-automação quando uma mentoria passa do dia seguinte sem gravação na LearnWorlds | Todo dia às 4h30 |
| [`rascunho/`](rascunho/) | "Rascunho IA → Supabase (a cada 5 min)", `ID_WORKFLOW_RASCUNHO` | Gera o rascunho de WhatsApp de cada ticket aberto: o planejador monta o plano, o `gpt-6-luna` escreve e os guardrails conferem; grava em `rascunhos` ([spec](../../.specs/features/rascunho-ia/spec.md), [design v4](../../.specs/features/rascunho-guardrails/design.md)) | A cada 5 minutos, das 5h50 às 22h |
| Outro repositório: `mevclinic-student-platform/onboarding/tools/n8n/` (repositório interno da MEVBrasil) (`meet-lw-sync.js`, `build-meet-lw.py`, `workflow-meet-lw.ts`) | "Presença Meet → LW (ter–sáb 0h)", `SH0PIhFgDbOZYOMY`, e o subfluxo de aprovação `Zz9ehODylumMDx2V` (`workflow-meet-lw-aprovacao.ts`) | Lê a presença das mentorias no log de auditoria do Meet (50% ou mais do tempo) e marca a atividade como concluída na LearnWorlds; pergunta ao CX no Slack o que não casa, como e-mail do Meet sem cadastro na LearnWorlds | Terça a sábado à 0h |

Nenhum workflow do n8n abre ou fecha tickets: isso é a função `public.processar_carga`, chamada pela carga diária ([`docs/rotina-diaria-claude.md`](../../docs/rotina-diaria-claude.md)).

A fonte do fluxo de presença fica no repositório do onboarding porque divide o gerador e os testes com os outros fluxos de lá; mude por lá, não copie para cá.

Nos workflows com pasta aqui e no de presença, **o disparo manual é dry-run**: lê tudo, mas não grava no Supabase nem avisa no Slack.

## Workflows com fonte (pasta própria)

- `<fluxo>.js`: a lógica dos nós Code, em funções puras, sem nada do n8n.
- `teste-<fluxo>.js`: testes dessas funções. Rodam com `python3 roda-teste.py` (usa o JavaScript do macOS, sem precisar de Node).
- `build.py`: junta a lógica e gera `workflow-<fluxo>.ts`, no formato do Workflow SDK do n8n.
- `workflow-<fluxo>.ts`: o workflow inteiro, pronto para criar ou atualizar no n8n.

Para mudar um fluxo: edite o `.js`, rode `python3 roda-teste.py`, rode `python3 build.py` e atualize o workflow no n8n com o `.ts` gerado. Não edite os nós Code direto no n8n: a mudança se perde na próxima geração.

## Workflows sem fonte: export em JSON

No n8n, abra o workflow, menu `⋯` > **Download**, e salve em `workflows/<nome-do-workflow>.json`.

## Antes de commitar

- O `.ts` e o JSON levam o nome e o id de cada credencial do n8n, nunca a chave. Tudo bem.
- Procure chaves coladas direto em nós (cabeçalho `Authorization`, `apikey`, `Bearer`, `sk-`). Se aparecer, troque por uma credencial do n8n.
- Nada de dado de aluno: testes e casos de dry-run usam dados fictícios ou `[Nome]`; no JSON, tire dados fixados (*pinned data*) de teste.
