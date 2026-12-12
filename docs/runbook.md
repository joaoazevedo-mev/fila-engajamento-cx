# Runbook da fila de engajamento

O que fazer quando algo da fila para ou precisa mudar. Para entender o sistema, comece por [`arquitetura.md`](arquitetura.md); para a carga diária, [`rotina-diaria-claude.md`](rotina-diaria-claude.md).

**Regra geral:** se a carga do dia falhar, a fila continua com os tickets do dia anterior. Ninguém perde trabalho. Não force a carga à mão para "destravar".

## 1. Conferência diária (2 minutos, antes das 9h)

```sql
-- carga de hoje
select snapshot_date, status from cx_v1.rotina_execucoes order by snapshot_date desc limit 3;

-- rascunhos de hoje por status
select status, count(*) from public.rascunhos
 where gerado_em >= current_date group by status;

-- progresso da LearnWorlds gravado hoje (n8n das 4h30)
select max(data_foto) from public.lw_progresso_aula;
```

O esperado: carga `processada`; rascunhos quase todos `pronto`; progresso com a data de hoje. Avisos automáticos chegam em `#alertas-automação`.

## 2. Sintoma, causa e o que fazer

| Sintoma | Onde conferir | O que fazer |
|---|---|---|
| A fila não mudou desde ontem | `rotina_execucoes` do dia | Sem linha: a tarefa agendada não rodou (conector desconectado, aprovação pendente, conta sem acesso). Rode à mão ([rotina, seção 5](rotina-diaria-claude.md#5-operação-do-dia-a-dia)). `bloqueada`: leia a coluna `checagem`; queda de volume costuma ser o lake atrasado (Tiago) ou uma base do Notion mudada (Carol) |
| Ticket sem rascunho há mais de 10 minutos | Workflow `ID_WORKFLOW_RASCUNHO` no n8n, aba de execuções | Se o workflow estiver desligado, ligue. Se a execução falhou, veja o erro: chave da OpenAI vencida ou sem cota é o caso mais comum. O app continua funcionando sem rascunho; a líder escreve à mão |
| Rascunho `reprovado` | `rascunhos.checagens` e `rascunhos.erro` do ticket | Os guardrails barraram o texto 3 vezes. A líder escreve à mão ou pede "Nova versão". Se o mesmo motivo se repetir em vários tickets, é caso para ajustar o planejador (seção 5) |
| Progresso das aulas desatualizado | `max(data_foto)` de `lw_progresso_aula`; workflow `ID_WORKFLOW_PROGRESSO`, aba de execuções | Veja o erro da execução das 4h30. Falha costuma ser a API da LearnWorlds fora do ar ou a credencial vencida. O disparo manual é dry-run: serve para conferir a correção, mas não grava; quem grava é a execução agendada ([`src/n8n/`](../src/n8n/README.md)) |
| Presença em mentoria não aparece | Fluxo "Presença Meet → LW" (`SH0PIhFgDbOZYOMY`, terça a sábado à 0h) | Veja se há pergunta pendente no Slack (e-mail do Meet sem cadastro na LearnWorlds). Se a credencial do Meet perdeu acesso aos relatórios, o fluxo para e avisa |
| Analista não consegue entrar | Tela **Equipe** do app (só admin) | Confira se o e-mail está cadastrado e ativo. Só analistas e admin entram |
| Ticket aberto para quem não devia | Painel do ticket | A analista fecha com o motivo `ticket_indevido` ou `fora_do_escopo`. Se o mesmo erro se repetir, é regra a revisar (seção 4) |
| Aluno com dois tickets abertos | `select user_id, count(*) from tickets where status <> 'fechado' group by 1 having count(*) > 1` | Não deveria acontecer. Feche o mais novo como `ticket_indevido` e registre o caso para investigar |

## 3. Chaves de liga e desliga

Ficam numa linha só, em `public.parametros`. Mudar uma chave muda a fila a partir da próxima carga. Só mude com decisão da Carol, e registre no [`CHANGELOG.md`](../CHANGELOG.md).

| Chave | Valor em 11/12 | O que faz |
|---|---|---|
| `ticket_verde_ativo` | ligado | Abre o ticket verde preventivo |
| `ticket_azul_ativo` | desligado | Ticket azul de boas-vindas; a régua final fica para a v1.1 ([regras](regras-v1.md)) |
| `falta_compensada_ativa` | ligado | Não abre ticket por falta quando o aluno já viu a gravação |
| `fechar_auto_sem_contato` | ligado | Fecha sozinho o ticket do aluno que voltou antes do contato |
| `max_ciclos_sem_resposta` | 3 | Depois de 3 tickets seguidos fechados sem resposta, o aluno sai da fila |
| `queda_maxima_carga_pct` | 20 | Bloqueia o dia se uma entrada vier mais de 20% menor que no dia anterior |
| `limite_semanal_modo` | `semana_calendario` | Como conta o limite de tickets por semana |
| `prazo_base`, `dias_uteis_conferencia` | `abertura`, 2 | De onde conta o prazo do ticket e quantos dias úteis a líder tem |

Para desligar o rascunho de IA sem mexer no banco, desative o workflow `ID_WORKFLOW_RASCUNHO` no n8n.

## 4. Mudar uma regra da fila

1. A Carol decide a mudança. Anote o motivo.
2. Escreva o SQL em `src/supabase/<nome>.sql`, com o reverso em `<nome>_reverter.sql` e os testes, como nas migrações que já estão lá.
3. Rode o teste contra uma cópia dos dados do dia antes de aplicar.
4. Aplique no Supabase depois das 6h (fora da janela da carga das 5h41) e confira a fila no app.
5. Atualize [`regras-v1.md`](regras-v1.md) e o `CHANGELOG.md`, por PR.

Se algo der errado, aplique o `_reverter.sql`. O Supabase está no plano gratuito, sem backup automático: o reverso é a única volta.

## 5. Mudar o rascunho de IA

1. Edite o `.js` em `src/n8n/rascunho/` (planejador, guardrails ou prompt).
2. `python3 src/n8n/rascunho/roda-teste.py`: tem que passar tudo.
3. Rode o eval com o juiz e compare com a rodada anterior ([painel de evals](04-painel-de-evals.md)). Não suba versão com mais reprovadas que a atual.
4. `python3 src/n8n/rascunho/build.py` e atualize o workflow no n8n com o `.ts` gerado. Nunca edite os nós Code direto no n8n.

## 6. Datas que mudam a operação

| Data | O que acontece | O que fazer antes |
|---|---|---|
| até 17/12/2026 | O acesso do Felipe cai em 18/12, e a tarefa agendada da carga está na conta dele | O João recria a tarefa na própria conta e desliga a do Felipe ([rotina, seções 2 a 4](rotina-diaria-claude.md#2-pré-requisitos-da-conta-de-quem-vai-assumir)) |
| 22/12/2026 a 04/01/2027 | Recesso: a carga roda, mas a regra no banco não abre tickets | Nada; conferir no dia 05/01 que a fila voltou a abrir |
| Quando entrar mais dado real | Supabase gratuito, sem backup | Passar para o plano pago |

## 7. A quem chamar

| Assunto | Quem |
|---|---|
| Regra, processo, líderes | Carol |
| Lake, dbt, ingestão das 3h | Tiago |
| n8n, Supabase, app no Lovable, rascunho de IA, evals e a tarefa da carga | João |
