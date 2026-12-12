# Fila de engajamento do CX · MevClinic

> **Em uma frase:** uma fila diária que mostra a cada analista de CX quais alunos do MevClinic contatar, por quê e com qual mensagem, antes que o aluno pare de vez. **Produto de uso interno** da MEVBrasil, construído no trabalho final da Certificação FDE (Delta Academy).

| | |
|---|---|
| Patrocinador | Caio (CEO) |
| Dona do processo | Carol (CX) |
| Equipe do projeto | João Azevedo (FDE) · Felipe Moreira (FDE) |
| Situação | Em produção desde 26/11/2026 nas turmas NCL, com as três líderes · versão 1.0 em 12/12/2026 · banca em 15/12/2026 |

> ⚠️ **Nenhum dado real de aluno entra neste repositório.** Exemplos e testes usam dados sintéticos (`data/amostra-sintetica.csv`). Chaves e senhas ficam fora do git: só `.env.example`, sem valores.

---

## 1. O que é

Hoje o contato do CX com o aluno segue o calendário das mentorias. Este projeto troca isso por um contato guiado pelo comportamento de cada aluno: regras sobre os dados do data lake detectam quem está em risco, abrem um ticket na fila da analista responsável e registram cada contato feito. A analista decide e envia; o sistema detecta, prioriza e prepara (nível 2 de automação).

## 2. Dor e problema

**A dor, como o CX descreve (shadowing de 15/10/2026):** a turma é revisada em bloco, uma vez por semana, na ordem das mentorias. Quem está desengajado não tem tratamento específico e raramente responde. O contato com quem parou costuma acontecer tarde, e não fica registrado em lugar nenhum.

**O problema, em números:**

> Valores em reais multiplicados por um fator de confidencialidade, os mesmos do deck da banca. Percentuais e contagens são reais.

| Fato | Número | Fonte e período |
|---|---|---|
| Perda líquida com cancelamentos no MevClinic | **R$ 185 mil/mês** (5,3 cancelamentos/mês) | Dashboard de cancelamentos, nov/25 a out/26 |
| Cancelamentos com o aluno parado há mais de 30 dias antes do pedido | **41% a 50%** | Atividade real na LearnWorlds (lake) × Funil de Cancelamentos |
| Perda que nasce antes da abertura da turma ou nos primeiros 60 dias | **2 em cada 3 reais** | 42 cancelamentos com data de pedido, nov/25 a out/26 |
| Alunos parados que voltam a estudar | **65%** com 7 dias parado · **52%** com 14 · **31%** com 30 | Coorte de 495 alunos das turmas ativas (lake) |
| Contatos do CX registrados em sistema | **nenhum** | Shadowing e mapa das bases |
| Tempo do CX em engajamento | ~17 h/mês somadas | Autodeclarado + shadowing |

**Problema em uma frase:** o MevClinic perde R$ 185 mil por mês com cancelamentos; em cerca de metade deles o aluno estava parado havia mais de 30 dias sem contato registrado, e dois em cada três reais perdidos nascem antes da abertura da turma ou nos primeiros 60 dias, porque o contato do CX segue o calendário das mentorias e não o comportamento de cada aluno.

## 3. O que resolve e o que não resolve

**O que muda no processo**

| Hoje | Com o sistema |
|---|---|
| Contato pelo calendário das mentorias, turma em bloco | Contato individual, disparado por um sinal do aluno |
| Quem parou é descoberto tarde | Sinal aos 14 dias, quando ainda há 1 chance em 2 de o aluno voltar |
| Risco de entrada percebido só depois | Aluno com sinal da venda entra como prioridade desde o primeiro dia |
| Contato não registrado | Cada contato registrado, com prazo por cor (regras em `docs/regras-v1.md`) |
| Mensagem escrita do zero | Rascunho personalizado com IA, revisado pela analista (fase 4) |

**Sinais que abrem ticket**, por fase:

1. **Fase 1:** 14 dias sem atividade real (amarelo); risco de entrada: pagamento prorrogado, espera longa até a primeira aula ou pendência na venda (vermelho); onboarding não concluído em 7 dias após o acolhimento ou falta na reunião de onboarding (vermelho).
2. **Fase 2:** mentoria em até 7 dias com conteúdo pendente.
3. **Fase 3:** falta na mentoria, com contato antes da próxima.
4. **Fase 4:** rascunho da mensagem com IA, para a analista revisar e enviar.

**O que não resolve (fora do escopo, de propósito)**

- **Cancelamento por motivo financeiro ou de saúde** (~43% dos motivos registrados): não depende de contato do CX.
- **Envio automático:** a analista sempre decide e envia.
- **A plataforma completa de back-office do CX**, que era o pedido original: fica para uma versão 2.
- **API oficial do WhatsApp:** na v1, a fila abre a conversa com a mensagem pronta e a analista registra o envio.
- **Turmas legadas:** o foco é o novo MevClinic; o legado vem depois.
- **Prova de causa:** sem grupo de controle (decisão do Comex de 09/11/2026), a leitura é antes × depois.

## 4. Indicadores

| Tipo | Indicador | Linha de base | Meta | Medido |
|---|---|---|---|---|
| Resultado | Retomada em 14 dias após o sinal de 14 dias parado | 52% (coorte histórica) | 60% | — |
| Resultado | Perda líquida mensal com cancelamentos | R$ 185 mil/mês | −R$ 36 mil/mês no 1º tri/2027 (amadurece ~108 dias após entrar no ar) | — |
| Adoção | Tickets contatados dentro do prazo da cor (vermelho no mesmo dia, amarelo em 2 dias úteis, verde em 3) | não medido (não há registro) | 90% a partir de dez/26 | — |
| Qualidade | Mensagens do eval reprovadas pelo juiz | não havia IA antes do projeto | 0 | — |
| Operação | Custo por rascunho de mensagem com IA | — | acompanhar, sem meta: US$ 0,00058 por rascunho é irrelevante perto do ganho | — |
| Proteção | Alunos com mais de um ticket aberto | — | 0 | — |
| Proteção | Horas semanais do CX em engajamento | ~4 h/semana | manter em até ~4 h/semana | — |

## 5. Como funciona

```mermaid
flowchart LR
    LW[LearnWorlds] --> ING[Ingestão diária 3h]
    NT[Notion: Turmas, Fichas, Alunos, Cancelamentos] --> ING
    ING --> BR[(Lake · bronze)]
    BR --> DBT[dbt · gold: alunos classificados]
    DBT --> N8N[n8n · abre tickets]
    N8N --> SB[(Supabase · tickets e contatos)]
    SB --> UI[Fila no Lovable]
    UI --> AN[Analista de CX]
    AN --> WA[WhatsApp]
    AN -- registra contato --> SB
    SB --> INT[Intermediário] --> BR
    MEET[Google Meet] --> N8NP[n8n · presença] --> LW
```

O desenho acima é o destino. Em 11/12/2026, metade dos dados já vem do lake, o Notion ainda é lido direto e as regras rodam no Supabase: caminho de cada dado na [ontologia, seção 3](docs/01-ontologia.md#3-caminho-do-dado-até-a-fila).

- **Regras:** ficam no pipeline de dados (dbt), não no n8n. São determinísticas e testáveis.
- **Banco da aplicação:** Supabase (região São Paulo). Migra para a AWS da empresa se o custo passar de US$ 40 a 50 por mês.
- **Presença:** o n8n lê o log de auditoria do Google Meet e marca a presença na LearnWorlds, que gera o evento `live_session_manually_attended`.

## 6. Como rodar

**Por onde começar:** [`docs/arquitetura.md`](docs/arquitetura.md) mostra o fluxo de um dia, do dado bruto à mensagem enviada. Tudo o que existe no Supabase (tabelas, funções, triggers e a ordem em que a rotina diária as aciona) está em [`docs/supabase.md`](docs/supabase.md).

O sistema tem quatro partes, e o código de duas delas fica fora deste repositório:

| Parte | O que faz | Onde está |
|---|---|---|
| **App da fila** (Lovable) | Tela das analistas: fila, painel do ticket, registro de contato, telas de admin | Projeto no Lovable; o código fica no Lovable. Prompts enviados: [`docs/lovable/`](docs/lovable/) |
| **Banco** (Supabase) | Tickets, eventos, equipe, feriados, rascunhos; RLS e funções RPC | Projeto `SEU_PROJETO`. SQL deste projeto: [`src/supabase/`](src/supabase/). As migrações da base do pipeline (`cx_v1_*` e `parte_*`, de 26/11) estão só no histórico de migrações do Supabase, sem cópia aqui |
| **Rotina diária** (tarefa agendada do Claude) | Carga diária das entradas (Notion + lake) às 05:41; abre os tickets chamando `processar_carga` no banco | Prompt em [`src/claude/`](src/claude/); lógica nas funções `cx_v1.rotina_*` do Supabase. **Como rodar via Claude:** [`docs/rotina-diaria-claude.md`](docs/rotina-diaria-claude.md) |
| **Automações** (n8n, Railway) | Progresso diário da LearnWorlds, geração dos rascunhos com a OpenAI, presença do Meet | Fonte e testes em [`src/n8n/`](src/n8n/) |

**Evals do prompt.** Precisam de Python 3.12 e [uv](https://docs.astral.sh/uv/) (o `python3` do macOS é antigo e não serve). A chave fica em `OPENAI_API_KEY` ou em `~/.openai_credenciais.env`, nunca no repositório.

```bash
uv run --python 3.12 --with openai evals/gerar_v4.py gpt-6-luna --esforco high
```

Mais opções em [`evals/README.md`](evals/README.md). Variáveis de ambiente: veja `.env.example`.

**Como contribuir**

- Toda mudança entra por pull request, com descrição: o que muda, por quê e onde impacta.
- Feature nova começa com `spec.md` em [`.specs/features/`](.specs/), no formato da skill `tlc-spec-driven`, antes do código ([como](.specs/README.md)).
- Decisão que vale para o projeto todo vira um `AD-NNN` em [`.specs/STATE.md`](.specs/STATE.md) e um [ADR](docs/adr/).
- **Nunca** commitar: chaves e tokens (`.env`), `service_role` do Supabase, dados de aluno (nome, telefone, e-mail) nem as saídas dos evals (`*_saida.json`).

## 7. Falhas conhecidas e limites

Escolhas feitas por velocidade, com o caminho de migração anotado:

- **n8n na Railway**, fora da AWS da empresa: lê o lake com uma chave só de leitura. Migrar para a instância na AWS quando ela existir.
- **Supabase no plano gratuito**, sem backup automático: passar para o plano pago quando entrar dado real.
- **Presença no lake:** a tabela gold `fct_learnworlds_live_attendance` ainda descarta `live_session_manually_attended`. Precisa de ajuste no dbt.
- **Credencial do Meet** ligada à conta do João: se ela perder acesso aos relatórios, a presença para (há alerta).
- **Mentorias na LearnWorlds:** hoje só 2 turmas ativas têm as mentorias cadastradas.
- **Sem grupo de controle:** o efeito medido não separa o projeto de outras mudanças.

## 8. Handover

| Quem | O quê |
|---|---|
| Carol (dona do processo CX) | Opera a fila, valida as regras com o uso, decide mudanças de regra |
| Tiago (dados) | Mantém a ingestão, o lake e as tabelas do dbt |
| João Azevedo | Depois de 15/12: n8n, Supabase, app no Lovable, rascunho de IA e evals, e a tarefa agendada da carga diária, que recria na própria conta antes de o acesso do Felipe cair, em 18/12 ([como](docs/rotina-diaria-claude.md)) |

Por que não há passagem para outro time: a empresa é pequena e não tem hoje uma equipe de sistemas para receber a fila. O João segue dono do sistema (n8n, Supabase, app, rascunho, evals e carga), com 8 h/mês previstas no custo. O risco é depender de uma pessoa; o que o reduz: o runbook abaixo, a carga que bloqueia o dia em vez de abrir ticket errado, o aviso em `#alertas-automação` e a Carol sabendo conferir se a carga rodou. Rever quando houver mais alguém de sistemas ou quando a carga for para o n8n.

O que fazer quando algo para ou precisa mudar: [`docs/runbook.md`](docs/runbook.md).

## 9. Equipe

| Entrega da residência | Dono | Apoio |
|---|---|---|
| 1 · Mapa de ontologia | João | Felipe |
| 2 · Contrato de sucesso | João | — |
| 3 · Sistema integrado | Felipe | João |
| 4 · Painel de evals | Felipe | João |
| 5 · Relatório de impacto | João | Felipe |
| 6 · Case assinado | João | — |

---

**Estrutura do repositório**

```
docs/              entregas 1, 2, 4, 5 e 6, e a documentação do sistema
  arquitetura.md     fluxo ponta a ponta, componentes e dados
  regras-v1.md       cores, sinais, prazos e quem cuida
  adr/               decisões de arquitetura
  integracoes/       fontes externas (LearnWorlds)
  lovable/           prompts enviados ao Lovable
  referencia/        protótipo da fila (dados fictícios)
.specs/            uma pasta por feature, no formato da skill tlc-spec-driven
  STATE.md           decisões do projeto (AD-NNN)
  features/          spec.md, design.md e tasks.md de cada feature
src/               código: SQL do Supabase, fluxos do n8n (entrega 3)
evals/             prompts de voz e do juiz, casos e scripts de geração e julgamento
data/              amostra-sintetica.csv (nunca dado real)
```
