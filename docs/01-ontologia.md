# 01 · Ontologia

O vocabulário da fila: quais coisas existem, como se ligam, em que estados ficam e quem pode mudar cada uma. Serve para o CX, os dados e o sistema falarem a mesma língua. Os nomes entre crases são os do banco (Supabase `SEU_PROJETO`, schema `public`), para quem for mexer no código.

- Regras de negócio (cores, prazos, travas): [`regras-v1.md`](regras-v1.md)
- Tabelas e funções: [`supabase.md`](supabase.md)
- Fluxo de um dia: [`arquitetura.md`](arquitetura.md)
- Como a carga diária é disparada: [`rotina-diaria-claude.md`](rotina-diaria-claude.md)

Retrato de 11/12/2026.

---

## 1. Mapa

```mermaid
erDiagram
    TURMA ||--o{ ALUNO : "tem"
    TURMA ||--|| LIDER : "é acompanhada por"
    TURMA ||--o{ MENTORIA : "tem"
    ALUNO ||--o{ SINAL_DIARIO : "gera um por dia"
    ALUNO ||--o{ PRESENCA : "tem"
    MENTORIA ||--o{ PRESENCA : "registra"
    SINAL_DIARIO }o--o{ MOTIVO : "acende"
    ALUNO ||--o{ TICKET : "recebe (no máximo 1 aberto)"
    TICKET }o--|{ MOTIVO : "carrega"
    LIDER ||--o{ TICKET : "é dona de"
    TICKET ||--o{ EVENTO : "histórico"
    TICKET ||--o{ RASCUNHO : "tem"
    TICKET ||--o| CONTATO : "registra"
    ALUNO ||--o{ SILENCIAMENTO : "pode ter"
    CARGA ||--o{ SINAL_DIARIO : "produz"
```

## 2. Entidades

### Do mundo do aluno (fontes externas, só leitura)

| Entidade | O que é | De onde vem | Chave |
|---|---|---|---|
| **Aluno** | Médico matriculado em uma turma do MevClinic 4.0 (turmas NCL) | LearnWorlds (cadastro e progresso) e ficha no Notion, que traz também o status da venda e da matrícula | `user_id` da LearnWorlds |
| **Turma** | Grupo de alunos que começa junto e segue a mesma trilha de mentorias. Código NCL + data de início (ex.: NCL270111) | Notion, base Turmas | `cohort` |
| **Líder** | Analista de CX que acompanha uma turma do início ao fim: Carol, Jéssica ou Tamires | Notion (campo líder da turma) | e-mail na tabela `equipe` |
| **Mentoria** | Encontro ao vivo da trilha, um por módulo, com data marcada | Notion, base Mentorias | id da mentoria |
| **Presença** | Se o aluno esteve na mentoria ao vivo ou assistiu à gravação depois | Lista do Meet + LearnWorlds → `presencas_mentoria` | aluno + mentoria |
| **Perfil** | Respostas do Form Perfil: razão de entrar, barreiras, objetivos | Notion → `alunos_perfil` | aluno |

### Do mundo da fila (criadas pelo sistema)

| Entidade | O que é | Tabela |
|---|---|---|
| **Carga** | A foto diária das fontes, tirada às 05:41. Sem carga processada, nenhum ticket muda | `cargas`, `cx_v1.rotina_execucoes` |
| **Sinal diário** | O estado de um aluno num dia: dias sem estudar, faltas, pendências, cor e motivos calculados | `sinais_diarios` |
| **Motivo** | Uma razão objetiva para falar com o aluno, com cor própria (seção 4) | `cx_v1.seed_cx_motivos` |
| **Ticket** | O pedido de contato para um aluno: cor, todos os motivos ativos, prazo e dona | `tickets` |
| **Evento** | Cada mudança do ticket (abriu, escalou de cor, contatado, fechado), com autor e data | `ticket_eventos` |
| **Rascunho** | Mensagem de WhatsApp sugerida pela IA para o ticket, e o texto que a líder de fato enviou | `rascunhos` |
| **Contato** | O registro de que a líder falou com o aluno: quando, por qual canal, observação curta | colunas `contatado_*` e `canal_contato` do ticket |
| **Silenciamento** | Pausa de novos tickets para um aluno (ex.: em tratamento de saúde, já em conversa de cancelamento) | `silenciamentos` |
| **Feriado** | Dia que não conta como útil, incluindo o recesso de 22/12/2026 a 04/01/2027 | `feriados` |
| **Equipe** | Quem entra no app e com que papel: analista ou admin | `equipe` |
| **Parâmetro** | Chaves e limites que ligam ou desligam partes da regra sem mudar código (ex.: `ticket_verde_ativo`) | `cx_v1.seed_cx_parametros` |

## 3. Caminho do dado até a fila

A seção 2 diz em que sistema cada dado nasce. Esta diz por onde ele passa até chegar à fila. O destino combinado com o time de dados é que **tudo venha do lake da empresa**, com as regras no dbt. Em 11/12/2026 metade do caminho já é assim.

### Hoje

A carga diária (tarefa agendada do Claude, 05:41) roda oito etapas definidas em `cx_v1.rotina_consultas` e grava cada resultado em uma tabela `raw_*` do schema `cx_v1`. O n8n grava o progresso por aula à parte, às 4h30.

| Dado | Origem | Por onde chega hoje | Tabela no lake |
|---|---|---|---|
| Contato do aluno (nome e e-mail na LearnWorlds) | LearnWorlds | **Lake** | `data_platform_gold_prod.dim_learnworlds_student_contact` |
| Cadastro, turma e onboarding na LearnWorlds | LearnWorlds | **Lake** | `data_platform_silver_prod.learnworlds_students` |
| Dias com atividade real | LearnWorlds | **Lake** | `data_platform_gold_prod.fct_learnworlds_access_daily` |
| Presença em live (inclusive a marcada pela automação do Meet) | LearnWorlds + Google Meet | **Lake** | `data_platform_silver_prod.learnworlds_events` |
| Turmas e líder | Notion | Notion direto, pelo conector do Claude | — |
| Mentorias | Notion | Notion direto | — |
| Fichas e alunos (status da formação, onboarding, matrícula, telefone) | Notion | Notion direto | — |
| Form Perfil | Notion | Notion direto | — |
| Progresso por aula | LearnWorlds | API da LearnWorlds, fluxo do n8n | — |

Depois da carga, as regras de cor, motivo e prazo rodam **no Supabase**, em funções SQL (`cx_v1.build_fila_diaria` e `public.processar_carga`). O HubSpot não é lido: o risco de entrada vem das fichas do Notion.

### Destino

| Peça | Para onde vai | Situação em 11/12/2026 |
|---|---|---|
| Notion (turmas, mentorias, fichas, alunos) | Tabelas silver e marts no `data-platform-dbt` | PR 81 em revisão pelo Tiago |
| Presença em live | `fct_learnworlds_live_attendance`, contando também a presença marcada pela automação do Meet | PR 77, revisado pelo Tiago |
| Sinais do dia (cor, motivos, prazo) | Uma tabela de sinais no gold, calculada no dbt | Depende do PR 81 |
| Orquestração da carga | n8n lendo o gold pelo Athena, com usuário próprio e acesso só às tabelas necessárias | Desenho revisado pelo Tiago; não está no ar |
| Progresso por aula | Continua no n8n, direto da API da LearnWorlds | Sem plano registrado para o lake |
| Tickets, contatos, rascunhos, equipe | Continuam no Supabase: são dados do produto, não da origem | — |

Quando o destino estiver no ar, a regra passa a viver no dbt, revisada por PR no repositório de dados, e o Supabase recebe os sinais prontos. Os nomes das entidades desta ontologia não mudam.

## 4. Motivos e cores

A cor do ticket é a **mais alta** entre os motivos ativos. Dois amarelos ao mesmo tempo viram vermelho.

| Motivo (`reason_code`) | Em palavras | Cor | Prazo do 1º contato |
|---|---|---|---|
| `risco_entrada` | Pagamento prorrogado, pendência na venda ou espera de 60 dias ou mais até a 1ª aula | Vermelho | Mesmo dia útil |
| `onboarding_travado` | Onboarding não concluído 7 dias após o acolhimento, ou falta na reunião de onboarding | Vermelho | Mesmo dia útil |
| `inativo_30d` | 30 dias sem atividade real na LearnWorlds | Vermelho | Mesmo dia útil |
| `inativo_14d` | 14 dias sem atividade real (login não conta) | Amarelo | 2 dias úteis |
| `falta_mentoria` | Faltou à mentoria e não viu a gravação | Amarelo | 1 dia útil |
| `conteudo_pendente` | Mentoria em até 3 dias úteis com vídeo de teoria do módulo pendente | Verde | 1 dia útil antes da mentoria |
| `azul_meio_espera` | Turma futura com espera longa: contato a cada 15 dias úteis até a semana da abertura | Azul | 3 dias úteis |

O azul existe no banco desde 10/12/2026 e está **desligado** (`ticket_azul_ativo = false`). A régua final, decidida em 11/12, fica para a v1.1 (seção 8).

## 5. Estados do ticket

```mermaid
stateDiagram-v2
    [*] --> aberto: carga do dia acende um motivo
    aberto --> aberto: muda de cor ou ganha motivo
    aberto --> contatado: líder registra o contato
    aberto --> fechado: fecha sem contato
    contatado --> fechado: líder confere o desfecho
    fechado --> [*]
```

| Estado | Significado | Quem muda |
|---|---|---|
| `aberto` | Precisa de contato até o prazo | Sistema abre; líder age |
| `contatado` | A líder falou com o aluno; falta conferir se ele respondeu ou voltou | Líder (`registrar_contato`) |
| `fechado` | Encerrado, com motivo obrigatório | Líder (`fechar_ticket`) ou sistema |

**Motivos de fechamento**

| Motivo | Quem fecha | Quando |
|---|---|---|
| `respondeu` | Líder | O aluno respondeu ao contato |
| `mensagem_extra` | Líder | Não respondeu; mandou no máximo mais uma mensagem e encerrou |
| `contato_recente` | Líder | Já tinha falado com o aluno sobre isso na mesma semana |
| `cancelou` | Líder | O aluno pediu cancelamento |
| `fora_do_escopo` | Líder | O caso é de outra área (financeiro, saúde) |
| `ticket_indevido` | Líder | O sinal estava errado |
| `voltou_sem_contato` | Sistema | O aluno voltou a estudar antes do contato |
| `saiu_da_populacao` | Sistema | O aluno saiu da população da fila (turma, pausa, transferência) |
| `preventivo_expirou` | Sistema | Ticket verde cuja janela passou sem contato |
| `azul_expirou` | Sistema | Ticket azul cuja janela passou sem contato (só quando o azul for ligado) |

## 6. Regras que valem para todas as entidades

- **Um ticket aberto por aluno.** Vários motivos ficam no mesmo ticket.
- **Um contato por semana por aluno**, somando todas as cores.
- **A dona é sempre a líder da turma no Notion.** Mudou de turma, muda a dona.
- **O prazo conta até o contato**, não até a resposta.
- **Dia útil** é sempre calculado com a tabela `feriados`. No recesso não se abrem tickets.
- **Ninguém muda cor ou prazo à mão.** O app só lê; toda gravação passa por funções RPC que tiram a autoria do login ([ADR 0002](adr/0002-gravacao-so-por-rpc.md)).
- **A IA não decide nada da fila.** Ela só escreve o rascunho a partir de um plano montado em código ([ADR 0006](adr/0006-planejador-voz-guardrails.md)).

## 7. Quem faz o quê

| Ação | Analista | Admin | Sistema |
|---|---|---|---|
| Ver todos os tickets | Sim | Sim | — |
| Registrar contato, fechar ticket, pedir nova versão do rascunho | Sim | Sim | — |
| Silenciar e reativar aluno | Sim | Sim | — |
| Editar equipe e feriados | — | Sim | — |
| Abrir ticket, mudar cor, calcular prazo | — | — | Sim |
| Gerar rascunho | — | — | Sim (n8n) |

Analistas: as líderes de CX. Admins: coordenação do CX e o time do projeto. Lista atual em `equipe`.

## 8. Fora do modelo da v1

- **Entrega** (prazo e entrega feita): sem fonte confiável na v1, então não há sinal de entrega não feita.
- **Extensão de prazo e pausa:** não há registro de quem está em extensão ou pausa. Quando o aluno pausado sai da população, o ticket fecha como `saiu_da_populacao`, e o sinal fica sem desfecho no indicador de retomada. É de propósito: contar como "não voltou" mudaria para trás um número já reportado quando o aluno voltasse da pausa.
- **Desfecho lido do WhatsApp:** a resposta do aluno é o que a líder registra, não o que está no DigiSac.
- **Azul v1.1:** só `azul_meio_espera`, para turmas NCL futuras com mais de 45 dias de espera; 1º contato 15 dias úteis após a entrada, repetido a cada 15 dias úteis até a semana da abertura; até 8 por líder por dia na estreia; dentro do limite único de um contato por semana. Boas-vindas, T−21 e T−7 saem, porque já são cobertos pelo acolhimento e pela régua de comunicação da turma.
