# Supabase · o que existe hoje

Retrato do projeto Supabase **`SEU_PROJETO`** em **10/12/2026**, tirado do catálogo do Postgres (`pg_class`, `pg_proc`, `information_schema.triggers`). As contagens de linhas são dessa data e servem só como ordem de grandeza.

- **Como a carga diária é disparada:** [`rotina-diaria-claude.md`](rotina-diaria-claude.md)
- **Visão geral do sistema:** [`arquitetura.md`](arquitetura.md)
- **SQL das migrações deste repositório:** [`src/supabase/`](../src/supabase/)

> Este inventário foi montado procurando, no texto de cada função, as chamadas a outras funções e os `insert`/`update`/`delete`/`from`/`join` de cada tabela. Ele mostra quem chama quem e quem grava onde, mas não substitui a leitura da função antes de mudar algo.

---

## 1. Os dois schemas

| Schema | Papel | Quem acessa |
|---|---|---|
| **`cx_v1`** | **Bastidores da carga.** Cópias cruas das fontes (`raw_*`), tabelas de configuração (`seed_*`), tabelas intermediárias por dia (`mart_*`) e as funções da rotina diária | Só a rotina (tarefa agendada do Claude, via conector Supabase) e o n8n. O app não lê |
| **`public`** | **O produto.** Tickets, eventos, rascunhos, equipe, feriados e as views que o app lê | App (Lovable, chave *publishable* + RLS), n8n (`service_role`) e a rotina, pelo final da carga |

Extensões instaladas: `plpgsql`, `pg_stat_statements`, `uuid-ossp`, `pgcrypto`, `supabase_vault`. **Não há `pg_cron`:** nada roda sozinho dentro do banco. Tudo é disparado de fora (tarefa agendada do Claude às 05:41, n8n e app).

---

## 2. Diagrama · a rotina diária em sequência

### 2.1 Visão da tarefa agendada

```mermaid
sequenceDiagram
    autonumber
    participant C as Claude (tarefa 05:41)
    participant SB as Supabase cx_v1
    participant N as Notion
    participant L as Data Lake

    loop 8 etapas: turmas, mentorias, fichas, contato, alunos, dias ativos, presença, form perfil
        C->>SB: rotina_consultas_v2(etapa)
        SB-->>C: fonte, destino, sql, data_source_urls, pular
        alt pular = true
            C->>SB: rotina_pular(destino)
        else fonte = notion
            C->>N: query-data-sources (modo sql)
            N-->>C: JSON {results}
            C->>SB: carregar_raw(destino, JSON)
        else fonte = lake
            C->>L: query(sql)
            L-->>C: JSON {columns, rows}
            C->>SB: carregar_raw(destino, JSON)
        end
    end
    C->>SB: rotina_finalizar()
    SB->>SB: checar_entradas()
    alt entradas ok
        SB->>SB: carregar_dia() → build_dia → atualizar_presencas → processar_carga
        SB-->>C: status processada (ou ja_processada)
    else algo falhou
        SB-->>C: status bloqueada (tickets intactos)
    end
    C-->>C: relatório curto (push)
```

### 2.2 Funções e tabelas, na ordem em que são acionadas

```mermaid
flowchart TD
    subgraph E["Etapas 1 a 8 (uma vez por etapa)"]
        RC2[cx_v1.rotina_consultas_v2] --> RC[cx_v1.rotina_consultas]
        RC2 --> RESC[rotina_emails_sem_contato]
        RC2 --> RUSP[rotina_users_sem_perfil]
        RC --> RTI[rotina_turma_ids]
        RC --> RE[rotina_emails]
        RC --> RUI[rotina_user_ids]
        CR[cx_v1.carregar_raw] --> RL[rotina_linhas]
        CR ==> RAW[(raw_notion_turmas · raw_notion_mentorias · raw_notion_fichas<br/>raw_lw_student_contact · raw_lw_students · raw_lw_active_days<br/>raw_lw_live_attendance · raw_notion_form_perfil)]
        CR ==> RCR[(rotina_cargas_raw)]
        RP[cx_v1.rotina_pular] ==> RCR
    end

    E --> RF[cx_v1.rotina_finalizar]
    RF --> CHK[cx_v1.checar_entradas]
    CHK -. lê .-> RAW
    CHK -. lê .-> RCR
    CHK -- ok --> CD[cx_v1.carregar_dia]
    CHK -- falhou --> BLQ[status bloqueada]
    RF ==> REX[(rotina_execucoes)]

    CD --> BD[cx_v1.build_dia]
    BD --> BS[1 · build_signals_daily] ==> M1[(mart_cx_student_signals_daily)]
    BD --> BSN[2 · build_signals_daily_notion] ==> M2[(mart_cx_student_signals_daily_notion)]
    BD --> BF[3 · build_fila_diaria] ==> M3[(mart_cx_fila_diaria)]
    M1 -.-> BF
    M2 -.-> BF

    CD --> AP[cx_v1.atualizar_presencas] ==> PM[(public.presencas_mentoria)]
    CD ==> PUB[(public.alunos_contato · turmas_notion<br/>sinais_diarios · alunos_perfil)]
    M3 -.-> PUB

    CD --> PC[public.processar_carga]
    PC --> ARF[aplicar_regras_falta] ==> SD[(sinais_diarios)]
    PC ==> TK[(public.tickets)]
    PC ==> CG[(public.cargas)]
    PC --> MF[marcar_falta_nos_tickets] ==> TK
    PC --> CP[calcular_prazo] --> SDU[somar_dias_uteis] --> DU[dia_util]
    TK -- trigger --> TES[tickets_eventos_sistema] ==> TE[(ticket_eventos)]

    TK --> APP[App: v_fila]
    TK --> N8N[n8n: criar_pedidos_rascunho a cada 5 min]
```

Legenda: seta cheia = chama; seta dupla (`==>`) = grava; pontilhada = lê.

### 2.3 O que `carregar_dia` faz, passo a passo

1. Se `public.cargas` já tem o dia como `processada`: refaz só os marts (`build_dia`) e as presenças, devolve `ja_processada` e **não mexe em tickets**.
2. `build_dia`: `build_signals_daily` (inatividade, a partir de `raw_lw_active_days`) → `build_signals_daily_notion` (turmas, fichas e mentorias do Notion) → `build_fila_diaria` (junta os dois, aplica as regras de cor e motivos de `seed_cx_motivos`).
3. `atualizar_presencas`: presença em cada mentoria da trilha → `public.presencas_mentoria`.
4. Copia para o `public`: `alunos_contato` (nome, e-mail, telefone normalizado), `turmas_notion` (líder), `sinais_diarios` (um registro por aluno no dia) e `alunos_perfil` (Form Perfil).
5. `public.processar_carga(dia, linhas, forcar => true)`:
   - trava contra execução concorrente (`pg_advisory_xact_lock`) e contra processar fora de ordem;
   - `aplicar_regras_falta` (falta compensada por gravação assistida);
   - fecha tickets: aluno saiu da população, verde preventivo expirado, azul expirado, aluno voltou sem contato (se `parametros.fechar_auto_sem_contato`);
   - atualiza turma, dona (líder) e cor (só sobe; recalcula prazo);
   - **abre tickets novos só em dia útil** (`dia_util`, que usa `feriados`, incluindo o recesso), respeitando silenciamento, limite semanal e ciclos sem resposta;
   - `marcar_falta_nos_tickets`;
   - grava o resumo em `public.cargas` com `status = 'processada'`.

---

## 3. Tabelas

### 3.1 `cx_v1` · cópias cruas das fontes (`raw_*`)

Atualizadas a cada rodada por `carregar_raw` (upsert pela chave de cada fonte). Contêm dado pessoal; não são lidas pelo app.

| Tabela | Linhas | Origem (etapa) | Conteúdo |
|---|---:|---|---|
| `raw_notion_turmas` | 22 | Notion · `1_notion_turmas` | Turmas, status, líder, datas |
| `raw_notion_mentorias` | 34 | Notion · `2_notion_mentorias` | Mentoria × turma |
| `raw_notion_fichas` | 71 | Notion · `3_notion_fichas` | Fichas acadêmicas (**e-mail, telefone**) |
| `raw_lw_student_contact` | 71 | Lake · `4_lake_contato` | `gold.dim_learnworlds_student_contact` (**PII**) |
| `raw_lw_students` | 71 | Lake · `5_lake_alunos` | Cadastro e onboarding na LearnWorlds |
| `raw_lw_active_days` | 920 | Lake · `6_lake_dias_ativos` | `gold.fct_learnworlds_access_daily` onde `is_active_day` |
| `raw_lw_live_attendance` | 116 | Lake · `7_lake_presenca` | Eventos de presença ao vivo (inclui `live_session_manually_attended`) |
| `raw_notion_form_perfil` | 61 | Notion · `8_notion_form_perfil` | Só as colunas autorizadas do Form Perfil (sem faturamento) |

### 3.2 `cx_v1` · configuração (`seed_*`), mantida à mão

| Tabela | Linhas | Para quê |
|---|---:|---|
| `seed_cx_parametros` | 11 | Parâmetros das regras (dias de inatividade, janelas etc.) |
| `seed_cx_motivos` | 11 | Motivos de ticket: código, origem, cor, gravidade, texto |
| `seed_cx_turma_curso_learnworlds` | 3 | Turma do Notion × curso na LearnWorlds (hoje NCL67 a NCL69) |
| `seed_cx_notion_turma_status_ativa` | 2 | Status de turma que podem estar ativos |
| `seed_cx_notion_formacao_status_fila` | 18 | Status da formação do aluno que entram na fila |
| `seed_cx_mentoria_tipo_modulo` | 11 | Tipo de mentoria × módulo, com `tema_curto` |
| `seed_notion_usuarios` | 3 | ID de usuário do Notion → nome e e-mail da líder. Necessária porque a consulta SQL do Notion devolve a pessoa só como `user://<id>`. Usada em `carregar_raw` de turmas. Ver seção 7 |
| `seed_cx_conteudo` | 125 | Catálogo de conteúdos para enviar (episódios do MEVHACK). Desativar, não apagar |
| `seed_cx_conteudo_especialidade` | 162 | Conteúdo indicado por especialidade, com ordem de envio |

### 3.3 `cx_v1` · intermediárias por dia (`mart_*`)

Uma linha por aluno × `snapshot_date`, acumulando o histórico.

| Tabela | Linhas | Gravada por |
|---|---:|---|
| `mart_cx_student_signals_daily` | 2.528 | `build_signals_daily` |
| `mart_cx_student_signals_daily_notion` | 2.798 | `build_signals_daily_notion` |
| `mart_cx_fila_diaria` | 2.463 | `build_fila_diaria` |

### 3.4 `cx_v1` · controle da rotina

| Tabela | Linhas | Para quê |
|---|---:|---|
| `rotina_cargas_raw` | 120 | Uma linha por etapa carregada ou pulada (dia, tabela, linhas). Base da checagem de volume |
| `rotina_execucoes` | 15 | Uma linha por dia: status, checagem e resultado de `rotina_finalizar` |

### 3.5 `cx_v1` · backups de migração

`backup_ticket_verde_v1` (3), `backup_ticket_verde_v1_1` (1), `backup_ticket_verde_v1_2` (1), `bkp_ticket_azul_v1` (10). Guardam a definição antiga das funções para os scripts `*_reverter.sql`. Não apagar enquanto o reverso puder ser necessário.

### 3.6 `public` · produto

| Tabela | Linhas | Gravada por | Lida por |
|---|---:|---|---|
| `tickets` | 96 | `processar_carga`, `marcar_falta_nos_tickets`, `registrar_contato`, `fechar_ticket` | App (`v_fila`), n8n |
| `ticket_eventos` | 421 | Trigger `tickets_eventos_sistema`, `registrar_contato`, `fechar_ticket` | App |
| `sinais_diarios` | 2.464 | `carregar_dia`, `aplicar_regras_falta` | `processar_carga`, app, n8n |
| `cargas` | 39 | `processar_carga` | App (rodapé "atualizado em") |
| `alunos_contato` | 66 | `carregar_dia` | App (só equipe) |
| `alunos_perfil` | 60 | `carregar_dia` | App, n8n |
| `turmas_notion` | 22 | `carregar_dia` | `processar_carga` (dona do ticket), n8n |
| `presencas_mentoria` | 145 | `atualizar_presencas` | `v_fila`, n8n, `processar_carga` |
| `lw_progresso_aula` | 10.370 | **n8n às 4h30** (foto do dia por aluno × aula) | `build_fila_diaria`, `atualizar_presencas`, n8n |
| `rascunhos` | 39 | `criar_pedidos_rascunho`, `pegar_pedidos_rascunho`, `pedir_rascunho`, `registrar_envio` | App, n8n |
| `silenciamentos` | 12 | `silenciar_aluno`, `reativar_aluno` | `processar_carga`, app |
| `equipe` | 7 | Admin no app | `papel_atual` (RLS) |
| `feriados` | 32 | Admin no app | `dia_util` e derivados |
| `parametros` | 1 | À mão | Regras de prazo, chaves (`ticket_verde_ativo` etc.) |
| `motivos_catalogo` | 11 | À mão | `aplicar_regras_falta`, app |
| `risco_modelo_diario` | 767 | Rotina "risco-modelo-paralelo" (`src/modelo-risco`) | Só comparação; não alimenta tickets |

---

## 4. Views

| View | Schema | Para quê |
|---|---|---|
| `v_fila` | public | **Tela principal do app:** tickets com aluno (`alunos_contato`), dona (`equipe`), motivos, prazo, situação (atrasado, vence hoje...), link do WhatsApp, mentorias e perfil |
| `v_kpi_prazo` | public | Indicador de contato dentro do prazo da cor |
| `v_kpi_retomada` | public | Indicador de retomada após o sinal |
| `v_rascunho_entrada` | public | Entrada do modelo até a v3.2. Sem uso desde 03/12; remoção no PR #20 |
| `v_risco_modelo_paralelo` | public | Regra × modelo de risco, mesmo nº de contatos. Só `service_role` |
| `v_card_fila` | cx_v1 | Card do aluno montado direto dos marts e das `raw_*` (versão de bastidor; o app usa `v_fila`) |
| `v_conteudo_sequencia` | cx_v1 | Ordem dos conteúdos por especialidade (`proximo_conteudo_aluno`) |
| `int_notion_ficha_aluno` | cx_v1 | Ficha do Notion × aluno da LearnWorlds |
| `int_notion_mentoria_turma` | cx_v1 | Mentoria × turma já normalizada |

---

## 5. Funções

### 5.1 Rotina diária (`cx_v1`), chamadas pela tarefa agendada

| Função | Chamada por | O que faz |
|---|---|---|
| `rotina_consultas_v2(etapa)` | **Claude** | Devolve a consulta da etapa. Marca `pular` nas etapas 4 e 8 quando não há aluno novo |
| `rotina_consultas(etapa)` | `rotina_consultas_v2` | Monta o SQL de cada etapa, filtrado pelas turmas e alunos ativos |
| `carregar_raw(destino, json)` | **Claude** | Recusa resultado `truncated`; converte o JSON (Notion ou lake) em linhas, grava na `raw_*` e registra em `rotina_cargas_raw`. Na etapa de turmas, resolve a líder por `seed_notion_usuarios` |
| `rotina_pular(destino)` | **Claude** | Registra a etapa como pulada (0 linhas) |
| `rotina_finalizar()` | **Claude** | `checar_entradas` → `carregar_dia` se ok; grava `rotina_execucoes`; devolve o resumo |
| `checar_entradas(dia)` | `rotina_finalizar` | Confere se cada `raw_*` chegou e com volume coerente com o dia anterior |
| `carregar_dia(dia)` | `rotina_finalizar` | Ver seção 2.3 |
| `build_dia(dia)` | `carregar_dia` | Chama os três `build_*` em ordem |
| `build_signals_daily(dia)` | `build_dia` | Dias sem atividade, onboarding |
| `build_signals_daily_notion(dia)` | `build_dia` | Turma, status da formação, mentorias |
| `build_fila_diaria(dia)` | `build_dia` | Cor e motivos finais do aluno no dia |
| `atualizar_presencas(dia)` | `carregar_dia` | Presença por aluno × mentoria |

Auxiliares: `rotina_turma_ids`, `rotina_turma_ids_base`, `rotina_emails`, `rotina_emails_sem_contato`, `rotina_user_ids`, `rotina_users_sem_perfil`, `rotina_linhas` (JSON → linhas), `sql_lista` (array → lista SQL), `normalizar_telefone` (E.164), `tema_mentoria` (título curto), `hoje_sp` (data de São Paulo).

### 5.2 Processamento de tickets (`public`)

| Função | Chamada por | O que faz |
|---|---|---|
| `processar_carga(dia, linhas, forcar)` | `carregar_dia` | Abre, escala, transfere e fecha tickets (ver 2.3). `SECURITY DEFINER` |
| `aplicar_regras_falta(dia)` | `processar_carga` | Falta na mentoria compensada pela gravação |
| `marcar_falta_nos_tickets(dia)` | `processar_carga` | Leva a falta para o ticket aberto |
| `calcular_prazo(cor, motivos, base)` | `processar_carga` | Prazo pela cor e motivo, em dias úteis |
| `rank_cor(cor)` | `processar_carga` | Ordem das cores para escalar |

### 5.3 Ações do app (RPC, `SECURITY DEFINER`, autoria pelo login)

`registrar_contato`, `fechar_ticket`, `silenciar_aluno`, `reativar_aluno`, `pedir_rascunho`, `registrar_envio`. Todas checam `papel_atual()` ([ADR 0002](adr/0002-gravacao-so-por-rpc.md)).

### 5.4 n8n

| Função | O que faz |
|---|---|
| `criar_pedidos_rascunho()` | Cria um pedido de rascunho para cada ticket aberto sem rascunho |
| `pegar_pedidos_rascunho(limite)` | Reserva os pedidos para a rodada do n8n |
| `proximo_conteudo_aluno(user_id)` | Próximo conteúdo do catálogo para o aluno |
| `checar_rascunho(texto[, entrada])` | Checagens até a v3.2. Sem uso desde 03/12 (a v4 usa os guardrails do n8n); remoção no PR #20 |

### 5.5 Utilitárias e segurança

`hoje_sp`, `dia_util`, `somar_dias_uteis`, `dias_uteis_antes`, `dias_uteis_entre` (sempre com `feriados`); `email_atual`, `papel_atual` (RLS).

---

## 6. Triggers

| Tabela | Quando | Função | Efeito |
|---|---|---|---|
| `tickets` | `AFTER INSERT`, `BEFORE UPDATE` | `tickets_eventos_sistema()` | Registra em `ticket_eventos` toda mudança feita pelo sistema |
| `rascunhos` | `BEFORE UPDATE` | `rascunhos_tocar()` | Atualiza `atualizado_em` |
| `equipe` | `BEFORE INSERT/UPDATE` | `equipe_antes_gravar()` | E-mail em minúsculas, grava quem adicionou/alterou, proíbe trocar o e-mail e impede ficar sem nenhum admin ativo |

---

## 7. Pontos de atenção encontrados no levantamento

- **RLS desligada** em `cx_v1.rotina_cargas_raw`, `cx_v1.rotina_execucoes` e `cx_v1.seed_notion_usuarios`. Não há problema se o schema `cx_v1` não estiver exposto na API do Supabase. Vale confirmar em *Settings → API → Exposed schemas*.
- **Funções duplicadas por versão:** `rotina_consultas` e `rotina_consultas_v2` (a tarefa usa só a v2, que chama a v1 por dentro). `cx_v1.hoje_sp` e `public.hoje_sp` existem nos dois schemas.
- **Sem uso desde 03/12:** `v_rascunho_entrada` e `checar_rascunho`. Desde o ADR 0006, a entrada do modelo é montada pelo `planejador.js` e o texto é conferido pelo `guardrails.js`, os dois no n8n. As 12 regras da `checar_rascunho` foram portadas para lá. A remoção, com reverso testado, está em `src/supabase/remover_rascunho_v3.sql` (PR #20).
- **Líder de turma depende de cadastro manual.** Na consulta SQL do Notion, a coluna "Líder de turma" vem só com o ID (`["user://1cad872b-..."]`), sem nome nem e-mail. `carregar_raw` traduz o ID por `seed_notion_usuarios`, que hoje tem 3 pessoas (Caroline, Tamires e Jéssica). Se uma líder que não está na seed assumir uma turma ativa:
  - `raw_notion_turmas.lider_email` fica vazio, e `checar_entradas` gera o **alerta** "turma X sem líder conhecido" no relatório diário. É só alerta: o dia não é bloqueado;
  - `processar_carga` copia a dona vazia para os tickets abertos da turma, que **perdem a dona**. Os tickets novos já nascem sem dona (`sem_dona` na `v_fila`).
  - Para corrigir, inserir a pessoa na seed (`notion_user_id`, `nome`, `email`). O ID e o e-mail podem ser vistos com a ferramenta de usuários do conector Notion. Também dá para automatizar isso na rotina, numa etapa que resolve os IDs desconhecidos pelo conector e grava na seed.
- **Ordem obrigatória:** `processar_carga` recusa processar um dia anterior a outro já processado. Se um dia ficar `bloqueado`, o dia seguinte processa normalmente e o bloqueado fica sem processamento.
