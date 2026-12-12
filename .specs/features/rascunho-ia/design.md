# Rascunho de mensagem com IA Design

**Spec**: `.specs/features/rascunho-ia/spec.md`
**Status**: Draft

> Design retroativo (30/11/2026): descreve o que foi construído e testado entre 26 e 30/11. As decisões de projeto estão em [AD-001](../../STATE.md), [AD-003](../../STATE.md) e [AD-005](../../STATE.md).

---

## Architecture Overview

O banco guarda os rascunhos, monta a entrada do modelo (menos a linha "Plataforma") e controla a fila de pedidos. O n8n é o único que chama a OpenAI; ele preenche a linha "Plataforma" com o progresso que o fluxo diário "Progresso LW → Supabase" grava em `lw_progresso_aula`. O app só lê o rascunho e grava, por RPC, o pedido de nova versão e o texto enviado.

```mermaid
flowchart LR
    CARGA[Carga diária 5h41] --> CP[criar_pedidos_rascunho]
    APP_NV[App: Nova versão] --> PR[pedir_rascunho]
    CP --> R[(rascunhos)]
    PR --> R
    N8N[n8n a cada 5 min] --> PP[pegar_pedidos_rascunho]
    PP --> R
    N8N --> VE[v_rascunho_entrada]
    LWD[n8n 4h30: Progresso LW] --> LPA[(lw_progresso_aula)]
    N8N --> LPA
    N8N --> PM[(presencas_mentoria)]
    N8N --> OAI[OpenAI gpt-6-luna]
    N8N --> CH{10 checagens}
    CH -- passou --> R
    CH -- falhou de novo --> R
    R --> APP[Painel do ticket]
    APP --> RE[registrar_envio]
    RE --> R
    APP --> WA[WhatsApp da líder]
```

---

## Code Reuse Analysis

### Existing Components to Leverage

| Component | Location | How to Use |
| --- | --- | --- |
| `papel_atual()`, `email_atual()` | `src/supabase/acesso-fila-cx.sql` | Acesso e autoria em `pedir_rascunho` e `registrar_envio` |
| Padrão de gravação por RPC | `src/supabase/acesso-fila-cx.sql` ([AD-002](../../STATE.md)) | Mesmo padrão de `registrar_contato`: `security definer`, `revoke` explícito |
| `hoje_sp()` | banco | Data de hoje na entrada e no limite diário de pedidos |
| `v_fila`, `presencas_mentoria`, `sinais_diarios`, `turmas_notion` | banco (pipeline do Felipe) | Fatos da entrada do modelo |
| Checagens dos evals | `evals/gerar_v3.py` | As mesmas 12 regras de `checar_rascunho` |
| Formato da entrada | `evals/casos_v3.json` | A view monta o texto no mesmo formato testado; o n8n só preenche `{{PLATAFORMA}}` |

### Integration Points

| System | Integration Method |
| --- | --- |
| Supabase | Migração `src/supabase/rascunhos_v1.sql` (só cria objetos novos; desfaz com `rascunhos_v1_reverter.sql`) |
| n8n | `service_role`: chama `criar_pedidos_rascunho`, `pegar_pedidos_rascunho` e `checar_rascunho`, lê `v_rascunho_entrada`, `lw_progresso_aula` e `presencas_mentoria`, e grava o resultado em `rascunhos` com `PATCH ... where id = ...` |
| OpenAI | Chave só no n8n; modelo e prompt de [AD-003](../../STATE.md) |
| LearnWorlds | Indireto: o fluxo "Progresso LW → Supabase" (4h30) grava `/users/{id}/courses/{cid}/progress` de todos os alunos em `lw_progresso_aula`; o fluxo do rascunho lê a tabela e preenche `{{PLATAFORMA}}` ([integração](../../../docs/integracoes/learnworlds.md)). Até 02/12 a ideia era chamar a API por ticket |
| App (Lovable) | Prompt 9 de [`docs/lovable/prompts-fase2.md`](../../../docs/lovable/prompts-fase2.md) |

---

## Components

### Tabela `rascunhos`

- **Purpose**: Guarda cada versão gerada e o texto enviado; é também a fila de pedidos do n8n.
- **Location**: `src/supabase/rascunhos_v1.sql`, seção 1
- **Interfaces**: `select` para `authenticated`; nenhuma gravação direta pelo app.
- **Dependencies**: `tickets` (`on delete cascade`).
- **Reuses**: RLS "está na equipe ativa".

### `pedir_rascunho(p_ticket_id uuid) returns rascunhos`

- **Purpose**: A analista pede outra versão; descarta a atual e cria uma `pendente`.
- **Location**: `src/supabase/rascunhos_v1.sql`, seção 2
- **Interfaces**: `supabase.rpc('pedir_rascunho', { p_ticket_id })`
- **Dependencies**: `papel_atual()`, trava do ticket (dois cliques seguidos não criam duas versões).
- **Reuses**: padrão de `registrar_contato`.

### `registrar_envio(p_rascunho_id bigint, p_texto text, p_texto_sugerido text default null) returns rascunhos`

- **Purpose**: Grava o texto final quando a analista clica em "Abrir WhatsApp". Pode ser chamada mais de uma vez; fica o último texto. Desde a v2, grava também o texto sugerido (valor inicial da caixa, com os marcadores trocados); uma chamada sem ele mantém o que já estava.
- **Location**: `src/supabase/rascunhos_v1.sql`, seção 2; assinatura atual em `src/supabase/rascunhos_v2_edicao.sql`
- **Interfaces**: `supabase.rpc('registrar_envio', { p_rascunho_id, p_texto, p_texto_sugerido })`
- **Dependencies**: `email_atual()`.

### `criar_pedidos_rascunho() returns int` e `pegar_pedidos_rascunho(p_limite int default 10) returns setof rascunhos`

- **Purpose**: Criar um pedido por ticket aberto que nunca teve rascunho; entregar até `p_limite` (máx. 50) pedidos já como `gerando`.
- **Location**: `src/supabase/rascunhos_v1.sql`, seção 3
- **Interfaces**: só `service_role`.
- **Dependencies**: `pegar_pedidos_rascunho` primeiro descarta pedidos de tickets que não estão mais abertos; depois pega `pendente`, `erro` com menos de 3 tentativas e `gerando` preso há 15+ minutos, com `for update skip locked`.

### View `v_rascunho_entrada`

- **Purpose**: Montar o texto de entrada do modelo no formato dos evals.
- **Location**: `src/supabase/rascunhos_v1.sql`, seção 4
- **Interfaces**: só `service_role`; colunas `ticket_id`, `user_id`, `turma`, `primeiro_nome`, `lider_primeiro_nome` e o texto.
- **Dependencies**: `tickets`, `sinais_diarios`, `presencas_mentoria`, `turmas_notion`, `equipe`.
- **Reuses**: o modelo recebe `[Nome]`, `[Líder]` e `{{PLATAFORMA}}`, nunca nomes.

### Workflow do n8n

- **Purpose**: Gerar, checar e gravar os rascunhos.
- **Location**: n8n da Railway, "Rascunho IA → Supabase (a cada 5 min)" (`ID_WORKFLOW_RASCUNHO`), ativo desde 02/12. Lógica, testes e gerador em [`src/n8n/rascunho/`](../../../src/n8n/rascunho/).
- **Interfaces**: das 5h50 às 22h, a cada 5 minutos. Disparo manual = dry-run com o caso D3 dos evals.
- **Linha Plataforma**: lê `lw_progresso_aula` (aula concluída = `status = 'completed'`) e `presencas_mentoria` do aluno. Para cada mentoria passada sem presença, diz se a gravação foi assistida, está sem visualização registrada ou ainda não está na plataforma; para cada módulo até o da próxima mentoria, dá uma faixa ("sem aulas concluídas", "com poucas aulas concluídas", "com cerca de metade concluída", "com a maior parte concluída", "praticamente completo", "completo"). Sem progresso nenhum: "sem registro de aulas na plataforma para este aluno."
- **Dependencies**: credencial da OpenAI e do Supabase no n8n (Railway); o fluxo "Progresso LW → Supabase" ter rodado no dia.

### Seção "Mensagem sugerida" no painel

- **Purpose**: Mostrar o rascunho editável, trocar `[Nome]` e `[Líder]` e abrir o WhatsApp com o texto.
- **Location**: repositório do Lovable, `src/lib/rascunho.ts` e painel do ticket (prompt 9)
- **Dependencies**: `pedir_rascunho`, `registrar_envio`, `v_fila.whatsapp_url`.

---

## Data Models

### `rascunhos`

| Coluna | Tipo | Para quê |
| --- | --- | --- |
| `id` | bigint, identity | Identificação |
| `ticket_id` | uuid → `tickets(id)`, `on delete cascade` | Ticket do rascunho |
| `versao` | int; único com `ticket_id` | 1, 2, 3… por ticket |
| `status` | text | `pendente`, `gerando`, `pronto`, `reprovado`, `erro`, `descartado` |
| `pedido_em`, `pedido_por` | timestamptz, text | Quando e quem pediu (`sistema` ou e-mail) |
| `entrada` | text | Texto exato enviado ao modelo |
| `prompt_versao`, `modelo` | text | Ex.: `v3_1`, `gpt-6-luna` |
| `texto` | text | Rascunho gerado |
| `checagens` | jsonb | Problemas das checagens automáticas |
| `tentativas`, `erro` | int, text | Chamadas feitas e mensagem de erro |
| `custo_usd`, `latencia_ms` | numeric(10,6), int | Custo e tempo da chamada |
| `gerado_em` | timestamptz | Quando ficou pronto |
| `texto_enviado`, `enviado_em`, `enviado_por` | text, timestamptz, text | O que a líder mandou, quando e quem (os três juntos ou nenhum) |
| `texto_sugerido` | text | Texto da caixa antes de qualquer edição, com `[Nome]` e `[Líder]` trocados. Só existe com envio (v2) |
| `editado` | boolean, calculado | `texto_enviado` ≠ `texto_sugerido`, ignorando espaços e quebras de linha nas pontas. Nulo se o app não mandou o sugerido (v2) |
| `atualizado_em` | timestamptz | Última mudança; destrava pedidos presos |

**Relationships**: um ticket tem várias versões e no máximo um rascunho ativo (`pendente`, `gerando`, `pronto` ou `erro`), pelo índice único parcial `rascunhos_um_ativo_por_ticket`. Rascunho `pronto` sempre tem `texto` e `gerado_em`.

---

## Checagens automáticas

> **Desde a v4 (03/12):** o fluxo não chama mais `checar_rascunho`. As 12 regras abaixo foram portadas para `src/n8n/rascunho/guardrails.js`, junto com as que conferem o texto contra o plano; ver [`rascunho-guardrails/design.md`](../rascunho-guardrails/design.md#3-guardrails-de-saída-código). Esta seção descreve a v3.x.

Rodam no banco, na função `checar_rascunho(p_texto, p_entrada)` ([cópia](../../../src/supabase/checar_rascunho.sql)), que o n8n chama por RPC no texto como sai do modelo, ainda com `[Nome]` e `[Líder]`. O resultado é a lista de problemas (vazia = passou), gravada em `rascunhos.checagens`. `evals/gerar_v3.py` tem as mesmas 12 regras (função `checar(msg, entrada)`), conferidas em 02/12 contra a função do banco em 32 textos, sem diferença. Ao mudar uma regra, mude as duas, para a avaliação medir o mesmo que a produção.

### As 12 regras

| # | Problema (texto gravado em `checagens`) | Regra | Postgres (testado no banco em 27/11) |
|---|---|---|---|
| 1 | `N caracteres (máx. 500)` | Mais de 500 caracteres | `char_length(texto) > 500` |
| 2 | `link mais de 1 vez` | O link `https://aulas.mevbrasil.com.br/` aparece mais de uma vez | `(char_length(texto) - char_length(replace(texto, 'https://aulas.mevbrasil.com.br/', ''))) / char_length('https://aulas.mevbrasil.com.br/') > 1` |
| 3 | `promete enviar a gravação` | A líder promete mandar a gravação (o aluno assiste na plataforma) | `texto ~* '\y(te mand\|vou te mandar\|te envi\|posso (te )?mandar\|posso (te )?enviar\|mando a grava\|envio a grava)'` |
| 4 | `sugere chamada ou 'X minutos'` | Sugere chamada, ligação ou "X minutos" | `texto ~* '\y(chamada\|videochamada\|ligação\|ligar\|call\|\d+\s*minutos)\y'` |
| 5 | `afirma que não assistiu` | Afirma que o aluno não assistiu (a plataforma às vezes não registra o que foi visto no celular) | `texto ~* '\y(você não assistiu\|não assistiu\|não viu)\y'` |
| 6 | `'ver junto o que priorizar'` | Frase proibida | `texto ~* 'ver(mos)? junto o que priorizar'` |
| 7 | `cita termo interno/proibido` | Cita cor, fila, ticket, sistema, monitoramento, status, pagamento, multa, cancelamento, atraso, boleto, cobrança, mensalidade, parcela | `texto ~* '\y(vermelho\|amarelo\|verde\|fila\|ticket\|sistema\|monitor\w*\|desengajad\w*\|status\|pagamento\|multa\|cancelament\w*\|atras\w*\|boleto\w*\|cobran\w*\|mensalidade\w*\|parcela\w*)\y'` |
| 8 | `título da mentoria solto (sem 'a mentoria')` | Título da mentoria sem "a mentoria" antes: "Como avaliar/prescrever/acompanhar/precificar" e os títulos das mentorias seguintes (Técnicas de Mudança, Venda de PA etc.). **Diferencia maiúscula**: só pega "Como avaliar" com C maiúsculo | `texto ~ '(?<!mentoria )\y(Como (avaliar\|prescrever\|acompanhar\|precificar)\|Técnicas de Mudança\|...)\y'` (note `~`, não `~*`; lista completa na [cópia](../../../src/supabase/checar_rascunho.sql)) |
| 9 | `usa 'vista' (preferir 'assistida')` | Palavra "vista" | `texto ~* '\yvista\y'` |
| 10 | `não começa com 'Oi, [Nome]'` | Não começa com "Oi, [Nome]" | `left(regexp_replace(texto, '^\s+', ''), 10) <> 'Oi, [Nome]'` |
| 11 | `cita valor em dinheiro` | Cita valor em reais ("R$ 5", "10 mil reais", "reais") | `texto ~* '(R\$\s*\d\|\y\d+([.,]\d+)?\s*(mil\|k)\s*(reais\|por mês\|/mês)\|\yreais\y)'` |
| 12 | `afirma falta ainda não confirmada` | A entrada diz "sem presença registrada até agora" e o texto afirma a falta ("faltou à", "sua ausência", "você não participou"…); "se você não participou" passa | ver [cópia](../../../src/supabase/checar_rascunho.sql) |

Na tabela acima, `\|` é só o escape do Markdown: no SQL é `|`.

### Cuidados no Postgres

- **`\b` no Postgres não é fronteira de palavra** (é backspace). Use `\y`. As expressões da tabela já usam `\y`.
- **Maiúsculas:** as regras 3 a 7 e 9 ignoram maiúsculas (`~*`). A regra 8 não ignora, por isso `~`.
- **Acentos e lookbehind:** testei no banco (Postgres 17.12, collation en_US.UTF-8). "ligação" é pego; "ligações", "filas", "verdejante", "statusx" e "visto" não são. O `(?<!mentoria )` funciona: "a mentoria Como avaliar" passa, "Assista Como avaliar" é pego.

### O que o app já barra

Na hora de abrir o WhatsApp, o app bloqueia o botão se o texto estiver vazio, passar de 2000 caracteres ou ainda tiver `[`, `]` ou `{{` depois da troca dos marcadores.

---

## Error Handling Strategy

| Error Scenario | Handling | User Impact |
| --- | --- | --- |
| Texto reprovado nas checagens | Na 1ª vez, o n8n devolve o pedido a `pendente` e gera de novo no ciclo seguinte; na 2ª, grava `reprovado` com os problemas | "Sem mensagem sugerida para este ticket. Escreva direto no WhatsApp." e o botão "Gerar mensagem" |
| OpenAI fora do ar ou no limite | `erro`; `pegar_pedidos_rascunho` entrega de novo enquanto `tentativas < 3`. Rodada com `erro` avisa em #alertas-automação; o fluxo quebrado também avisa lá | Mesmo estado "Sem mensagem sugerida" |
| n8n parou no meio (`gerando` preso) | Entregue de novo depois de 15 minutos | "Gerando a mensagem. Pode levar alguns minutos." enquanto isso |
| Ticket fechado antes da geração | Pedido `descartado` no ciclo seguinte | Nenhum |
| Dois cliques em "Nova versão" | Trava do ticket; o segundo recebe erro | Toast com a mensagem do banco |

---

## Testes da migração

`src/supabase/rascunhos_v1_testes.sql` roda junto com a migração numa transação desfeita no fim. Em 30/11: 28 de 28 casos OK ([resultado](../../../src/supabase/rascunhos_v1_resultado.md)).

`src/supabase/rascunhos_v2_edicao_testes.sql` segue o mesmo formato. Em 04/12, num Postgres 16 local com as seções 1 e 2 da v1: 11 de 11 casos OK, com e sem rascunho pronto no banco; aplicar, reverter e reaplicar sem erro. RASC-12: A1, A2, B1 a B7, C1, C2.

Indicador de edição (desde a v2):

```sql
select date_trunc('week', enviado_em) as semana, enviado_por,
       count(*) filter (where editado is not null) as envios_medidos,
       round(100.0 * avg(editado::int), 1)          as pct_editados
  from public.rascunhos
 where enviado_em is not null
 group by 1, 2
 order by 1 desc, 2;
```

| Requisito | Casos |
| --- | --- |
| RASC-01 | A1, A2, A3, A4, A8, A9, D1 |
| RASC-03 | A5, A6, A10, A11 |
| RASC-06 | B10, B12, B13 |
| RASC-07 | B6, B7, B8, B9, B11 |
| RASC-09 | B1, B2, B3, B4, B5, C1, C2, C3, C4 |

Fluxo do n8n: 14 testes da lógica (montagem da linha "Plataforma", leitura da resposta da OpenAI, status final de cada pedido, resumo da rodada) em [`src/n8n/rascunho/teste-rascunho.js`](../../../src/n8n/rascunho/teste-rascunho.js), e dry-run com o caso D3 em 02/12. Ainda sem teste com ticket real (RASC-02) e sem teste do app (RASC-05, RASC-08) e do relatório (RASC-10).

---

## Risks & Concerns

| Concern | Location (file:line) | Impact | Mitigation |
| --- | --- | --- | --- |
| Quem troca `[Nome]` e `[Líder]` | comentário da seção 4 de `rascunhos_v1.sql` × prompt 9 | O comentário diz que é o n8n; o prompt 9 e as checagens dizem que é o app | Seguir o prompt 9 (o app troca) e corrigir o comentário na próxima migração |
| Linha "Plataforma" depende do fluxo das 4h30 | `lw_progresso_aula` | Se o fluxo de progresso falhar, o rascunho usa a foto anterior (ele só apaga a foto antiga quando a nova vem sem erro) | O fluxo de progresso avisa em #alertas-automação quando falha |
| Teste com e-mail real de uma analista | `src/supabase/rascunhos_v1_testes.sql` | O teste quebra se essa pessoa sair da equipe | Trocar por uma busca de analista ativa na próxima vez que o teste rodar |

---

## Tech Decisions (only non-obvious ones)

| Decision | Choice | Rationale |
| --- | --- | --- |
| Ticket com rascunho reprovado ou descartado | Não ganha pedido automático novo | Evita gastar todo dia com o mesmo caso; a analista pode pedir |
| `erro` conta como rascunho ativo | Sim, no índice único | Impede um pedido novo enquanto o antigo ainda vai ser tentado de novo |
| Limite de "Nova versão" | 3 por ticket por dia | Evita custo em loop |
