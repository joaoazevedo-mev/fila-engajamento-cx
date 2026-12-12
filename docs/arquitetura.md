# Arquitetura

Como as partes da fila se ligam, do dado bruto até a mensagem enviada. Os detalhes de cada feature estão em [`.specs/`](../.specs/), e o porquê das escolhas está nos [ADRs](adr/).

## Fluxo de um dia

1. **Carga (5h41).** Uma tarefa agendada do Claude ([como rodar](rotina-diaria-claude.md)) junta os dados do dia no Supabase: do lake, contato, cadastro, dias ativos e presença em live da LearnWorlds; do Notion, direto, turmas e líder, mentorias, fichas e Form Perfil. O progresso por aula chega antes, às 4h30, pelo n8n. Caminho de cada dado: [ontologia, seção 3](01-ontologia.md#3-caminho-do-dado-até-a-fila). Cada carga fica registrada em `cargas` (`snapshot_date`, `status`, `processada_em`).
2. **Tickets.** Com a carga processada, os sinais do dia viram tickets em `tickets`, com cor, motivos e prazo, e cada mudança vira uma linha em `ticket_eventos`. Tudo isso roda no banco: a própria carga chama `cx_v1.carregar_dia`, que monta os sinais (`build_dia`) e chama `public.processar_carga`. O n8n não abre nem fecha tickets; ele só lê os tickets abertos para gerar os rascunhos.
3. **Rascunhos.** O n8n cria um pedido de rascunho para cada ticket aberto sem rascunho e lê os fatos do aluno nas tabelas (`tickets`, `sinais_diarios`, `presencas_mentoria`, `lw_progresso_aula`, `alunos_perfil`, `turmas_notion`). O planejador, em código, decide o pedido da mensagem; o modelo (`gpt-6-luna`, prompt de voz v4) escreve a partir desse plano; os guardrails, em código, conferem o texto. O resultado vai para `rascunhos`. Texto bloqueado volta no ciclo seguinte com o que corrigir, até 3 tentativas ([ADR 0006](adr/0006-planejador-voz-guardrails.md)). A cada 5 minutos, o n8n também atende os pedidos de "Nova versão" feitos pelas analistas.
4. **Fila.** A analista entra com o Google, o app lê a `v_fila` e mostra os tickets por prazo e cor.
5. **Contato.** No painel, "Abrir WhatsApp" abre a conversa com o rascunho já preenchido e grava o texto final (`registrar_envio`). A analista envia pelo próprio WhatsApp e registra o contato (`registrar_contato`).
6. **Fechamento.** Depois da conferência, a analista fecha o ticket (`fechar_ticket`).

## Componentes

### App (Lovable)

- React + TypeScript, gerado e editado pelo Lovable. Lê o banco com a chave *publishable* e nunca usa `service_role`.
- Só lê tabelas e views. Toda gravação passa por funções RPC, que tiram a autoria do login ([ADR 0002](adr/0002-gravacao-so-por-rpc.md)).
- Telas: Fila, painel do ticket, Silenciados e Admin (Equipe e Feriados).
- Os prompts usados para construir o app estão em [`docs/lovable/prompts-fase2.md`](lovable/prompts-fase2.md). O repo do app tem um `AGENTS.md` com as regras que o Lovable precisa seguir.

### Banco (Supabase)

Inventário completo (os dois schemas, todas as tabelas, funções e triggers, com diagrama da rotina): [`supabase.md`](supabase.md).

Principais objetos, por quem usa:

| Objeto | Tipo | Usado por | Para quê |
|---|---|---|---|
| `v_fila` | view | app | Tickets abertos e contatados, já com aluno, motivos, prazo, mentorias e perfil |
| `tickets`, `ticket_eventos` | tabelas | app (leitura), pipeline | Ticket e histórico |
| `equipe` | tabela | app | Quem acessa e com que papel (analista ou admin) |
| `feriados` | tabela | app, banco | Dias não úteis, incluindo o recesso |
| `rascunhos` | tabela | app (leitura), n8n | Rascunhos da IA e fila de pedidos do n8n |
| `silenciamentos` | tabela | app (leitura) | Pausa de novos tickets para um aluno |
| `cargas` | tabela | app (rodapé), pipeline | Quando a fila foi atualizada |
| `presencas_mentoria` | tabela | `v_fila`, `v_rascunho_entrada` | Presença em cada mentoria da trilha |
| `v_rascunho_entrada` | view | ninguém, desde 03/12 | Texto de entrada do modelo até a v3.2; a v4 monta o plano no n8n. Removida por `remover_rascunho_v3.sql` |
| `checar_rascunho` | função | ninguém, desde 03/12 | Checagens até a v3.2; a v4 usa os guardrails do n8n. Removida por `remover_rascunho_v3.sql` |
| `papel_atual()`, `hoje_sp()`, `somar_dias_uteis()` | funções | app, n8n | Papel do usuário, data em São Paulo, prazos |
| `registrar_contato`, `fechar_ticket`, `silenciar_aluno` | RPC | app | Ações nos tickets |
| `pedir_rascunho`, `registrar_envio` | RPC | app | Nova versão do rascunho e texto enviado |
| `criar_pedidos_rascunho`, `pegar_pedidos_rascunho` | funções | n8n | Fila de geração dos rascunhos |

Regras de acesso: [`.specs/features/controle-de-acesso/spec.md`](../.specs/features/controle-de-acesso/spec.md).

### n8n

- Roda no Railway, com as credenciais da OpenAI e da LearnWorlds. É o único lugar com `service_role` e com a chave da OpenAI.
- Workflows: progresso diário da LearnWorlds (4h30, grava `lw_progresso_aula`), rascunho com IA (a cada 5 minutos) e presença do Meet. Lista, gatilhos e fonte em [`src/n8n/`](../src/n8n/).
- O rascunho tem as regras de negócio da mensagem em código (`src/n8n/rascunho/regras.js` e `planejador.js`) e as checagens em `guardrails.js`. Os mesmos arquivos rodam no eval.

### Fontes de dados

| Fonte | O que traz | Detalhes |
|---|---|---|
| LearnWorlds (API) | Estrutura dos cursos, progresso por aula, último login, tags de onboarding | [`integracoes/learnworlds.md`](integracoes/learnworlds.md) |
| Notion | Turmas e líder, mentorias com data e tipo, fichas acadêmicas (status, onboarding, matrícula, telefone) | Lido direto pela carga diária, etapas 1 a 3 ([`rotina-diaria-claude.md`](rotina-diaria-claude.md)) |
| Google Meet | Presença nas mentorias ao vivo da trilha | O fluxo "Presença Meet → LW" do n8n lê o log de auditoria do Meet e marca a presença na LearnWorlds (`live_session_manually_attended`); a carga lê esse evento no lake, etapa 7 ([`src/n8n/`](../src/n8n/README.md)) |
| Form Perfil | Razão de entrar, barreiras, objetivos | Base do Notion, lida direto pela carga, etapa 8 |

## Regras de negócio que atravessam as partes

- **Prazos** (combinados com a Carol em 16/11): vermelho no mesmo dia útil; amarelo em até 2 dias úteis (falta na mentoria: 1 dia útil); verde até 1 dia útil antes da mentoria (ticket verde preventivo, `ticket_verde_v1`, atrás da chave `parametros.ticket_verde_ativo`).
- **Recesso:** de 22/12/2026 a 04/01/2027 não se abrem tickets. Os prazos voltam a contar em 05/01.
- **Dias úteis** são sempre calculados com a tabela `feriados`, no banco (`somar_dias_uteis`) e no app.
- **Dona do ticket** é a líder da turma no Notion. Quem cobre férias troca o filtro de líder.
- **"Dias sem atividade"** depende do retrato diário, porque a LearnWorlds não informa a data de cada aula ([ADR 0004](adr/0004-inatividade-por-snapshot-diario.md)).

## Dados pessoais

- O app mostra o telefone do aluno só para quem está na equipe.
- O modelo recebe o aluno e a líder como os marcadores `[Nome]` e `[Líder]`. Nunca recebe telefone, e-mail, sobrenome nem o objetivo de negócio do Form Perfil (fora de `REGRAS.PERFIL_CAMPOS`).
- Os casos dos evals usam códigos, sem dados de aluno.
