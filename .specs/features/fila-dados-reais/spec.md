# Fila com dados reais Specification

> Spec retroativo (30/11/2026), no formato da skill `tlc-spec-driven`, a partir dos prompts 6, 7 e 8 enviados ao Lovable ([`docs/lovable/prompts-fase2.md`](../../../docs/lovable/prompts-fase2.md)). Sem linha `**Approved**:` porque ninguém aprovou este texto nesse formato. O código do app está no repositório do Lovable, fora deste.

## Problem Statement

O protótipo da fila rodava com dados fictícios (`src/data/mock.ts`). Para as analistas usarem no dia a dia, a fila precisa ler os tickets que o pipeline grava no Supabase, mostrar o motivo e o contexto de cada aluno e registrar as ações pelas funções do banco, sem que o app crie ou altere nada no schema.

## Goals

- [ ] A analista abre a fila e vê os tickets do dia, já filtrados nos dela, sem nenhum dado fictício.
- [ ] Toda ação feita no app (contato, fechamento, pausa) aparece no histórico do ticket com o autor certo.
- [ ] A fila avisa quando a carga do dia não chegou.

## Out of Scope

| Feature | Reason |
| --- | --- |
| Indicadores (`v_kpi_prazo`, `v_kpi_retomada`) | Esperam a decisão sobre os tickets antigos; senão o % no prazo nasce distorcido. |
| Histórico de tickets fechados por aluno | Fica para um próximo prompt. |
| Filtro e cards de ticket verde | Hoje não existe ticket verde; o código aceita `verde` se um dia vier. |
| Mostrar `perfil_objetivo_negocio_12m` | Decisão sobre o campo pendente; não aparece em lugar nenhum. |
| Criar tabelas, views, funções, policies ou migrations pelo Lovable | O schema é mantido fora do app ([AD-002](../../STATE.md)). |
| Mensagem sugerida pela IA no painel | Está na feature [rascunho-ia](../rascunho-ia/spec.md) (prompt 9). |

---

## Assumptions & Open Questions

| Assumption / decision | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Filtro inicial de líder | A própria fila, se o e-mail logado é dona de algum ticket; senão "Todas" | Todo mundo vê tudo; quem cobre férias troca o filtro | y |
| Dona do ticket | A líder da turma no Notion (`dona_email`, `dona_nome` na `v_fila`) | Mudança de 26/11; não há troca manual nem cobertura | y |
| "Hoje" | `hoje_sp()` do banco, não o relógio do navegador | Prazos iguais no app e no banco | y |
| Dias úteis no app | Calculados no front com a tabela `feriados` do banco | O app só mostra prazos; os prazos gravados vêm do banco | y |
| Mensagens de erro | `error.message` das funções, do jeito que vem | As funções já devolvem texto em português | y |
| Prompts aplicados | Prompts 6 a 8 enviados ao Lovable | No ar: a fila publicada lê o banco real desde 26/11. Os testes gerados pelo Lovable não foram conferidos | n |

**Open questions:** a linha "Prompts aplicados" acima.

---

## User Stories

### P1: A fila mostra os tickets reais ⭐ MVP

**User Story**: Como analista de CX, quero abrir a fila e ver quem preciso contatar hoje, em ordem de urgência, para cumprir o prazo de cada cor.

**Why P1**: É a tela principal do produto.

**Acceptance Criteria**:

1. WHEN uma analista abre a fila THEN o app SHALL listar as linhas da `v_fila`, que só traz tickets `aberto` e `contatado`.
2. The app SHALL ordenar a lista por `situacao` (atrasado, vence_hoje, conferir_hoje, no_prazo, aguardando_conferencia), depois por `cor_rank` decrescente, depois por `aberto_em` crescente.
3. WHEN a fila abre e o e-mail logado é dona de algum ticket THEN o app SHALL aplicar o filtro de líder nesse e-mail.
4. WHEN a fila abre e o e-mail logado não é dona de nenhum ticket THEN o app SHALL aplicar o filtro "Todas".
5. The app SHALL mostrar os cards Vermelhos, Amarelos, Atrasados e Conferir hoje contando só os tickets do filtro de líder ativo.
6. The app SHALL mostrar cada código de `motivos` com o rótulo combinado (por exemplo, `falta_mentoria` como "Faltou à mentoria") e, para um código desconhecido, o próprio código.
7. IF `sem_dona` é verdadeiro THEN o app SHALL mostrar o selo "líder inativa" na linha.
8. The app SHALL NOT mostrar dado fictício nem o aviso "Protótipo com dados fictícios".

**Independent Test**: Com a carga do dia, a lista bate em número e ordem com `select * from v_fila` ordenado pela mesma regra.

---

### P1: O painel do ticket mostra o contexto do aluno ⭐ MVP

**User Story**: Como analista, quero ver por que o aluno está na fila e o que sei dele, para escrever um contato que faça sentido.

**Why P1**: Sem o motivo e o contexto, o contato vira mensagem genérica.

**Acceptance Criteria**:

1. WHEN a analista abre um ticket THEN o painel SHALL mostrar `motivos_texto` e um chip por motivo.
2. IF `aluno_voltou` é verdadeiro THEN o painel SHALL mostrar o aviso "O sinal sumiu: o aluno voltou a estudar.".
3. IF `telefone_e164` é nulo ou `telefone_status` é diferente de `ok` THEN o painel SHALL esconder o botão do WhatsApp e mostrar "Telefone a confirmar".
4. WHEN `mentorias_realizadas` é maior que 0 THEN o painel SHALL mostrar `mentorias_resumo` do jeito que vem da `v_fila`.
5. IF `mentorias_realizadas` é 0 ou nulo THEN o painel SHALL mostrar "A turma ainda não teve mentorias.".
6. WHERE o aluno respondeu o Form Perfil (`perfil_respondido_em` preenchido) the painel SHALL mostrar razão de entrar, prática MEV, barreiras, principal barreira, apoio desejado e objetivo clínico em 12 meses.
7. IF o parse de `perfil_barreiras` falha THEN o painel SHALL mostrar o texto como veio.
8. WHEN a analista abre um ticket THEN o painel SHALL mostrar o histórico de `ticket_eventos` em ordem de data, com "sistema" para `por_email = 'sistema'`.

**Independent Test**: Abrir um ticket de aluno sem telefone, com perfil respondido e sem mentorias: aparecem "Telefone a confirmar", o perfil e "A turma ainda não teve mentorias.".

---

### P1: Ações só pelas funções do banco ⭐ MVP

**User Story**: Como analista, quero registrar contato, fechar e pausar pelo painel, para que tudo fique no histórico sem eu abrir o banco.

**Why P1**: O prazo só para de contar com o contato registrado.

**Acceptance Criteria**:

1. WHEN a analista registra contato THEN o app SHALL chamar `registrar_contato` com canal e observação de até 140 caracteres.
2. WHEN a analista fecha um ticket THEN o app SHALL chamar `fechar_ticket` com o motivo escolhido.
3. WHEN a analista escolhe fechar por `cancelou`, `fora_do_escopo` ou `ticket_indevido` THEN o app SHALL pedir confirmação com "O ticket será fechado e não reabre.".
4. WHEN a analista pausa novos tickets do aluno THEN o app SHALL chamar `silenciar_aluno` com data "até" de no máximo hoje + 60 dias e justificativa obrigatória.
5. WHILE uma ação está sendo enviada the app SHALL desabilitar o botão dela.
6. IF uma função devolve erro THEN o app SHALL mostrar `error.message` num toast.
7. The app SHALL NOT fazer `insert`, `update` ou `delete` direto em `tickets`, `ticket_eventos` ou `silenciamentos`.

**Independent Test**: Registrar contato num ticket aberto: o ticket passa para contatado e o histórico ganha o evento com o e-mail de quem está logado.

---

### P2: Aviso de carga do dia

**User Story**: Como analista, quero saber quando a fila foi atualizada, para não trabalhar com a lista de ontem sem perceber.

**Why P2**: A fila funciona sem isso, mas a analista pode agir sobre dado velho.

**Acceptance Criteria**:

1. The app SHALL mostrar no rodapé "Fila atualizada em dd/mm às hh:mm" com `processada_em` da última carga `processada`.
2. IF a última carga processada não é de hoje e hoje é dia útil THEN o app SHALL mostrar no topo "A fila de hoje ainda não foi carregada.".

**Independent Test**: Num dia útil sem carga, o aviso amarelo aparece no topo.

---

### P2: Silenciados e telas de admin

**User Story**: Como admin, quero ver os alunos pausados e gerenciar equipe e feriados pelo app.

**Why P2**: Necessário para operar sem o Supabase, mas a fila funciona antes.

**Acceptance Criteria**:

1. The app SHALL mostrar a aba "Admin" só quando `papel_atual()` devolve `admin`.
2. IF quem não é admin abre a rota de admin THEN o app SHALL redirecionar para a fila.
3. WHEN alguém abre "Silenciados" THEN o app SHALL listar os silenciamentos com `ate` maior ou igual a hoje.
4. The tela Equipe SHALL NOT oferecer botão de excluir.
5. WHEN o banco recusa uma mudança na equipe THEN o app SHALL mostrar a mensagem do banco.

**Independent Test**: Um analista não vê a aba Admin e, pela URL, volta para a fila.

---

## Edge Cases

- IF `dona_nome` vem vazio THEN o app SHALL mostrar `dona_email`.
- IF chega um tipo de evento desconhecido no histórico THEN o app SHALL mostrar o próprio código.

---

## Requirement Traceability

| Requirement ID | Story | Phase | Status |
| --- | --- | --- | --- |
| FILA-01 | P1: Fila com tickets reais | App (prompt 6, item 3) | Implementing |
| FILA-02 | P1: Painel do ticket | App (prompts 6 e 8) | Implementing |
| FILA-03 | P1: Ações pelas funções | App (prompt 6, item 5) | Implementing |
| FILA-04 | P2: Aviso de carga | App (prompt 6, item 6) | Implementing |
| FILA-05 | P2: Silenciados e admin | App (prompts 7 e 8) | Implementing |

**Coverage:** 5 requisitos, todos pedidos ao Lovable entre 26 e 27/11. Sem `tasks.md` nem `proofs.md`: cada prompt pediu testes das funções puras do app (dias úteis, ordenação, rótulos, parse de barreiras, eventos, seção Mentorias), que rodam no repositório do Lovable.

---

## Sources

- [`docs/lovable/prompts-fase2.md`](../../../docs/lovable/prompts-fase2.md) - prompts 6, 7 e 8, com os textos exatos de cada tela.
- Guia do Supabase do Felipe (26/11/2026), conferido no banco no mesmo dia - colunas da `v_fila` e funções.
- [mevbrasil/data-platform-dbt#65](https://github.com/mevbrasil/data-platform-dbt/pull/65) - regras iniciais na gold: 14 e 30 dias parado e onboarding.
- [mevbrasil/data-platform-dbt#66](https://github.com/mevbrasil/data-platform-dbt/pull/66) - presença só nas lives de mentoria da Trilha Fundamental (colunas `mentoria_live`, seed `cx_turma_curso_learnworlds`).
- [mevbrasil/data-platform-dbt#67](https://github.com/mevbrasil/data-platform-dbt/pull/67) - release do dbt com os PRs 65 e 66.
- [mevbrasil/data-platform#105](https://github.com/mevbrasil/data-platform/pull/105) - extrator do Notion: Turmas, Mentorias e Fichas acadêmicas no `notion_bronze`.
- [`docs/regras-v1.md`](../../../docs/regras-v1.md) - cores, prazos e quem cuida de cada ticket.
- [`docs/referencia/`](../../../docs/referencia/) - protótipo da fila com dados fictícios, só como referência.

---

## Success Criteria

- [ ] As analistas usam a fila real todos os dias úteis, sem planilha paralela.
- [ ] 90% dos tickets contatados dentro do prazo da cor a partir de dez/26 (indicador do README).
