# Rotina diária da fila (carga V1) · como rodar via Claude

A carga diária da fila **não roda no n8n nem no dbt**: roda como uma **tarefa agendada do Claude** (claude.ai), que lê o Notion e o data lake pelos conectores e grava no Supabase. Este documento explica o que a tarefa faz e como outra pessoa recria e opera a mesma rotina na própria conta do Claude.

> **Por que este documento existe:** a tarefa atual está na conta do Felipe (`trig_01KMomoiHmev4GkE71QRs9zC`, "Fila CX V1 carga diaria"). Tarefas agendadas pertencem a uma conta e **não podem ser transferidas**. Quando esse acesso cair, a rotina para e a fila deixa de ser atualizada. Alguém precisa recriá-la na própria conta **antes** disso.

| | |
|---|---|
| Nome da tarefa | `Fila CX V1 carga diaria` |
| Quando roda | Todo dia, 05:41 (horário de São Paulo) · cron `CRON_TZ=America/Sao_Paulo 41 5 * * *` |
| Duração típica | ~5 min (ex.: 10/12/2026, das 05:41 às 05:46) |
| Modelo | Claude Opus (`claude-opus-5-5` na tarefa atual) |
| Aprovações | Automáticas (`permission_mode: auto`): a tarefa roda sem ninguém olhando |
| Precisa do computador? | Não. Roda inteira na nuvem |
| Prompt | [`src/claude/rotina-diaria-prompt.txt`](../src/claude/rotina-diaria-prompt.txt) (cópia literal do prompt em produção em 10/12/2026) |
| Onde fica o histórico | Supabase `SEU_PROJETO`, tabela `cx_v1.rotina_execucoes` (uma linha por dia) e `cx_v1.rotina_cargas_raw` (uma linha por etapa carregada) |

---

## 1. O que a rotina faz

O Claude não decide nada de negócio. Toda a lógica (quais consultas rodar, como validar, como abrir tickets) está em funções do schema `cx_v1` no Supabase. O Claude só faz o papel de "carteiro": pede ao Supabase a consulta pronta, roda essa consulta na fonte certa e devolve o resultado ao Supabase.

```mermaid
flowchart LR
    C[Claude · tarefa agendada 05:41] -- 1. rotina_consultas_v2 --> SB[(Supabase cx_v1)]
    SB -- sql pronto --> C
    C -- 2. roda o sql --> NT[Notion]
    C -- 2. roda o sql --> LK[MEVBrasil Data Lake]
    C -- 3. carregar_raw JSON --> SB
    C -- 4. rotina_finalizar --> SB
    SB -- checar_entradas + carregar_dia --> T[(tickets, sinais_diarios, ...)]
    T --> N8N[n8n · rascunhos a cada 5 min]
    T --> APP[App da fila]
```

### As 8 etapas, nesta ordem

| Etapa | Fonte | Destino (`carregar_raw`) | O que traz |
|---|---|---|---|
| `1_notion_turmas` | Notion | `turmas` | Turmas, status e líder de cada turma |
| `2_notion_mentorias` | Notion | `mentorias` | Mentorias das turmas ativas |
| `3_notion_fichas` | Notion | `fichas` | Fichas dos alunos (telefone etc.) |
| `4_lake_contato` | Lake | `lw_contact` | `user_id` da LearnWorlds para e-mails ainda sem contato. **Pulada** quando todos já têm |
| `5_lake_alunos` | Lake | `lw_students` | Cadastro e onboarding na LearnWorlds |
| `6_lake_dias_ativos` | Lake | `lw_active_days` | Dias com atividade real |
| `7_lake_presenca` | Lake | `lw_live` | Presença nas mentorias ao vivo |
| `8_notion_form_perfil` | Notion | `form_perfil` | Respostas do Form Perfil de quem ainda não tem. **Pulada** quando todos já têm |

Para cada etapa:

1. `select cx_v1.rotina_consultas_v2('<etapa>')` devolve `fonte`, `destino`, `sql`, `data_source_urls` (só Notion) e `pular`.
2. Se `pular = true`: `select cx_v1.rotina_pular('<destino>')` e segue.
3. Roda o `sql` **sem mudar nada**: no Notion (`query-data-sources`, modo `sql`) ou no lake (`query`).
4. `select cx_v1.carregar_raw('<destino>', $j$<JSON>$j$::jsonb)` grava o resultado inteiro.

No fim, **sempre**: `select cx_v1.rotina_finalizar()`. Essa função roda `checar_entradas` (confere se cada tabela veio com um volume coerente com o dia anterior, entre outras checagens). Se estiver tudo certo, chama `carregar_dia`, que monta a fila e abre/fecha tickets. Se não, marca o dia como **bloqueada** e não mexe nos tickets: a fila fica com os dados do dia anterior, que é o comportamento desejado.

Status possíveis em `rotina_execucoes`:

| Status | Significado | O que fazer |
|---|---|---|
| `processada` | Entradas ok, dia processado | Nada |
| `ja_processada` | O dia já tinha sido processado (rodou duas vezes) | Nada; é seguro |
| `bloqueada` | Alguma entrada falhou na checagem | Ver seção 5 |

---

## 2. Pré-requisitos da conta de quem vai assumir

Antes de criar a tarefa, confira cada item **na conta do Claude de quem vai assumir** (de preferência uma conta da organização MEVBrasil, para não depender de uma pessoa):

| # | Requisito | Como conferir |
|---|---|---|
| 1 | Plano do Claude com **tarefas agendadas** | Em claude.ai, conseguir criar uma tarefa agendada (ou pedir ao Claude: "liste minhas tarefas agendadas") |
| 2 | Conector **Supabase** conectado, com acesso ao projeto `SEU_PROJETO` | A conta Supabase precisa ser membro da organização dona do projeto. Teste no chat: "rode `select cx_v1.hoje_sp()` no Supabase SEU_PROJETO" |
| 3 | Conector **Notion** conectado ao workspace da MEVBrasil, com acesso às bases abaixo | Teste no chat: "rode a etapa 1_notion_turmas da rotina, só a consulta, sem gravar" |
| 4 | Conector **MEVBrasil - Data Lake** (conector próprio da organização) habilitado | Teste no chat: "liste os bancos do MEVBrasil Data Lake". Se não aparecer, um admin da organização precisa liberar |
| 5 | Notificações push ligadas no app do Claude (opcional) | Para receber o relatório no celular ao fim de cada rodada |

**Bases do Notion que a conta precisa enxergar** (tirado de `rotina_consultas_v2` em 10/12/2026):

| Etapa | Base (`data_source_url`) |
|---|---|
| Turmas | `collection://ID_DA_BASE` |
| Mentorias | `collection://ID_DA_BASE` |
| Fichas | `collection://ID_DA_BASE` e `collection://ID_DA_BASE` |
| Form Perfil | `collection://ID_DA_BASE` |

**Tabelas do lake usadas:** `data_platform_gold_prod.dim_learnworlds_student_contact`, `data_platform_gold_prod.fct_learnworlds_access_daily` e tabelas de alunos e presença em `data_platform_gold_prod` / `data_platform_silver` (o SQL exato sai de `rotina_consultas`).

> Se o Notion ou o lake de quem assumir enxergar **menos** linhas que a conta do Felipe (permissão parcial), a `checar_entradas` vai bloquear o dia por queda de volume. Isso é um sinal de permissão, não de bug. Veja a seção 5.

---

## 3. Como criar a tarefa na sua conta (passo a passo)

### Opção A · pedindo ao próprio Claude (mais simples)

1. Abra uma conversa nova no Claude, com os conectores Supabase, Notion e MEVBrasil Data Lake ligados.
2. Envie a mensagem abaixo, colando o conteúdo de [`src/claude/rotina-diaria-prompt.txt`](../src/claude/rotina-diaria-prompt.txt) no lugar indicado:

   ```text
   Crie uma tarefa agendada chamada "Fila CX V1 carga diaria", que rode todo dia às 05:41
   no horário de São Paulo (CRON_TZ=America/Sao_Paulo 41 5 * * *), na nuvem (não precisa do
   meu computador), com notificação push ligada, com os conectores Supabase, Notion e
   MEVBrasil Data Lake, e com exatamente este prompt, sem mudar nada:

   <COLE AQUI O CONTEÚDO DE src/claude/rotina-diaria-prompt.txt>
   ```

3. Aprove o cartão da tarefa. Confira na resposta:
   - o horário (05:41 de São Paulo, não UTC);
   - se as rodadas aprovam ações **automaticamente**. Se a resposta disser que as rodadas vão pedir aprovação, abra a tarefa e ligue "Aprovar automaticamente" (se a organização permitir). Sem isso, a rotina para na primeira ferramenta e ninguém está acordado para aprovar às 05:41.

### Opção B · pela tela de tarefas agendadas

Crie a tarefa pela interface do claude.ai com os mesmos campos: nome, agenda diária 05:41 (fuso São Paulo), modelo Opus, conectores Supabase + Notion + MEVBrasil Data Lake, e o prompt do arquivo colado sem alterações.

### Regras ao copiar o prompt

- Cole **inteiro e sem editar**. As instruções "não edite o sql", "não divida o JSON" e "não contorne o bloqueio" são o que mantém a carga confiável.
- O prompt não tem segredo nenhum: chaves ficam nos conectores, não no texto.
- Se precisar mudar o prompt, mude primeiro o arquivo neste repositório (por PR) e depois a tarefa.

---

## 4. Primeira rodada e passagem de bastão

Faça nesta ordem para nunca ficar um dia sem carga e nunca ter duas tarefas rodando em paralelo:

1. **Teste manual no mesmo dia** em que a tarefa nova for criada, de preferência **depois** das 05:46 (quando a tarefa do Felipe já terminou): rode a tarefa nova uma vez à mão ("rodar agora" na tarefa, ou peça ao Claude "dispare agora a tarefa Fila CX V1 carga diaria"). O esperado é `status = ja_processada` com as 8 etapas carregadas sem erro. Isso prova que os três conectores funcionam na sua conta sem mexer na fila.
2. Confira no Supabase:
   ```sql
   select snapshot_date, tabela, linhas from cx_v1.rotina_cargas_raw
    where snapshot_date = cx_v1.hoje_sp() order by id;
   ```
   Compare as `linhas` da sua rodada com as da rodada das 05:41 da tarefa do Felipe: devem ser iguais (ou muito próximas). Diferença grande = permissão parcial no Notion ou no lake.
3. **Desligue a tarefa do Felipe** (ele mesmo, ou peça ao Claude na conta dele: "desative a tarefa Fila CX V1 carga diaria"). A partir do dia seguinte só a sua roda.
4. No dia seguinte, confira que `rotina_execucoes` tem a linha do dia com `processada`.

> Se as duas tarefas rodarem no mesmo dia por engano, não há dano: a segunda grava as entradas de novo e o `rotina_finalizar` devolve `ja_processada`, sem reabrir tickets.

---

## 5. Operação do dia a dia

### Onde olhar

- **Relatório da rodada:** chega como notificação/mensagem no Claude de quem é dono da tarefa, com data, status, tickets (abertos hoje, fechados hoje, abertos no total, vermelhos, azuis), bloqueios, alertas e etapas puladas ou com falha. Sem dado pessoal de aluno.
- **Histórico:**
  ```sql
  select snapshot_date, status, executado_em, checagem
    from cx_v1.rotina_execucoes order by snapshot_date desc limit 14;
  ```

### Quando o dia vier `bloqueada`

A fila continua mostrando os tickets do dia anterior; ninguém perde trabalho. Passos:

1. Leia `checagem` em `rotina_execucoes` do dia: ela diz qual tabela falhou e por quê.
2. Causas comuns:
   - **Etapa não carregada** (consulta falhou duas vezes, ou veio `has_more`/`truncated`): instabilidade do conector. Rode a tarefa de novo à mão mais tarde. Se carregar tudo, o `rotina_finalizar` processa o dia.
   - **Queda de volume** numa tabela: alguma base do Notion mudou (coluna renomeada, permissão retirada) ou o lake não atualizou (ingestão das 3h atrasada). Confirme com o Tiago (lake) ou com a Carol (Notion) antes de rodar de novo.
3. **Nunca** chame `carregar_dia` à mão nem edite as tabelas `raw_*` para "destravar". O bloqueio protege a fila de abrir ou fechar tickets com dado errado.

### Quando a tarefa nem rodou

- Veja em claude.ai a última execução da tarefa. Causas: plano/assinatura pausada, conector desconectado (refazer o login do conector), tarefa ficou pedindo aprovação (ligar aprovação automática).
- Dá para rodar à mão a qualquer hora do dia: as funções usam `cx_v1.hoje_sp()`, a data de hoje em São Paulo.

### Rodar sem tarefa agendada (emergência)

Numa conversa comum do Claude, com os três conectores ligados, cole o conteúdo de `src/claude/rotina-diaria-prompt.txt` como mensagem. O resultado é o mesmo da tarefa agendada.

---

## 6. Dependências e limites

- **Depende de três contas pessoais/organizacionais:** a do Claude (dona da tarefa), a do Supabase e a do Notion conectadas nela. Se qualquer uma perder acesso, a rotina para. Por isso a recomendação é usar uma conta da organização, não de uma pessoa.
- **Horário:** 05:41 vem depois da ingestão do lake (3h) e do progresso da LearnWorlds no n8n (4h30), e antes do expediente do CX. Mudar o horário para antes das 4h30 faz a fila usar dado do dia anterior.
- **Tamanho:** o JSON de cada etapa é colado inteiro no `execute_sql`. Se uma base crescer a ponto de o Notion devolver `has_more`, o dia passa a bloquear todo dia. A solução é mudar a consulta em `cx_v1.rotina_consultas` (paginação ou filtro), não o prompt.
- **Recesso (22/12 a 04/01):** a rotina continua rodando; quem impede abertura de tickets é a regra no banco.
- **Mudar a rotina:** a lógica está nas funções `cx_v1.rotina_consultas`, `rotina_consultas_v2`, `carregar_raw`, `checar_entradas`, `rotina_finalizar` e `carregar_dia`. Mudança nelas entra por PR com SQL em `src/supabase/` e reverso, como as demais migrações.
