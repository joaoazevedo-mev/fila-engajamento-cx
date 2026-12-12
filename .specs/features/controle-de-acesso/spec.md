# Controle de acesso Specification

> Spec retroativo (30/11/2026), no formato da skill `tlc-spec-driven`, a partir do doc "Fila CX: controle de acesso" de 17/11 e das mudanças de 26/11. Sem linha `**Approved**:` porque ninguém aprovou este texto nesse formato. SQL: [`src/supabase/acesso-fila-cx.sql`](../../../src/supabase/acesso-fila-cx.sql).

## Problem Statement

A fila mostra o telefone do aluno e registra quem fez cada contato. O app é feito no Lovable e fala com o Supabase direto do navegador, com a chave pública. Sem controle, qualquer conta @mevbrasil.com veria telefone de aluno, e qualquer pessoa logada poderia gravar outro autor ou mudar a cor e o prazo de um ticket pela API.

## Goals

- [ ] Nenhuma linha de `tickets`, `ticket_eventos`, `equipe` ou `feriados` é lida por quem não está ativo na `equipe` (conta fora da equipe e sem login).
- [ ] 100% dos contatos e fechamentos gravam como autor o e-mail de quem está logado.
- [ ] Os admins gerenciam a equipe e os feriados pela tela do app, sem abrir o Supabase no dia a dia.

## Out of Scope

| Feature | Reason |
| --- | --- |
| Troca manual da dona da turma | Removida em 26/11: a dona é sempre a líder da turma no Notion. As tabelas `turmas` e `coberturas` saíram do banco. |
| Cadastro de cobertura de férias | Removido em 26/11: quem cobre troca o filtro de líder na fila. |
| Apagar uma pessoa da equipe | Remover é desativar (`ativo = false`), para manter quem entrou, quem incluiu e quem tirou. |
| Login sem Google | O consentimento OAuth "Interno" já barra contas fora do Workspace MevBrasil. |
| Pontos facultativos (Carnaval, Corpus Christi) na tabela `feriados` | Fora até a empresa decidir. |

---

## Assumptions & Open Questions

| Assumption / decision | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Quantos admins | Pelo menos 2 ativos na implantação | A gestão não depende de uma pessoa só | y |
| Regra de leitura | Uma só para todas as tabelas: "está na equipe ativa", por `papel_atual()`, que lê o e-mail do JWT | Analistas veem tudo o que o admin vê, inclusive a lista da equipe | y |
| Tipo do id do ticket | `uuid` | É o que `registrar_contato` e `fechar_ticket` recebem | y |
| Valores aceitos | Status `aberto`/`contatado`/`fechado`; canal `whatsapp`/`telefone`/`outro` | São os que o app usa | y |
| Motivos de fechamento | `respondeu` e `mensagem_extra` para ticket `contatado`; `cancelou`, `fora_do_escopo` e `ticket_indevido` também para ticket `aberto` | O SQL de 17/11 só aceitava os dois primeiros; o prompt 6 do Lovable (26/11) já usa os outros três. Conferido em 11/12: a `fechar_ticket` do banco aceita `cancelou`, `fora_do_escopo`, `ticket_indevido` e `contato_recente` para ticket `aberto` | n |
| Feriados | Nacionais de 2026 e 2027, mais o recesso de 22/12/2026 a 04/01/2027 (tipo `recesso`) | Combinado com a Carol em 16/11 | y |
| "Mandei mais uma mensagem" | Fecha o ticket | Conta como resolvido o aluno ter sido abordado, não a resposta (Carol, 16/11) | y |

**Open questions:** a versão de `fechar_ticket` no banco (linha "Motivos de fechamento" acima).

---

## User Stories

### P1: Só a equipe de CX entra ⭐ MVP

**User Story**: Como líder do CX, quero que só a equipe veja a fila, para que telefone de aluno não fique aberto para a empresa toda.

**Why P1**: Sem isso o app não pode receber dado real de aluno.

**Acceptance Criteria**:

1. IF a conta Google não é do Workspace MevBrasil THEN o Google SHALL recusar o login com o erro 403 `org_internal`.
2. IF o e-mail logado não está ativo na tabela `equipe` THEN o app SHALL mostrar a tela "Acesso restrito" no lugar da fila.
3. IF o e-mail logado não está ativo na tabela `equipe` THEN o banco SHALL devolver zero linhas de `tickets`, `ticket_eventos`, `equipe` e `feriados`.
4. IF a chamada vem sem login (chave publishable) THEN o banco SHALL devolver zero linhas de todas as tabelas da fila.
5. WHEN um analista ou admin ativo abre a fila THEN o banco SHALL devolver todos os tickets e o telefone de cada aluno.

**Independent Test**: Entrar com uma conta @mevbrasil.com fora da equipe: aparece "Acesso restrito" e uma leitura direta pela API devolve zero linhas.

---

### P1: Contato e fechamento com autoria garantida ⭐ MVP

**User Story**: Como líder do CX, quero que cada contato registre quem o fez, para saber quem falou com cada aluno e medir o prazo.

**Why P1**: O indicador de prazo e o histórico do aluno dependem disso.

**Acceptance Criteria**:

1. WHEN a analista registra um contato THEN `registrar_contato` SHALL gravar em `contatado_por` o e-mail do JWT.
2. WHEN a analista registra um contato THEN `registrar_contato` SHALL mudar o ticket de `aberto` para `contatado` e criar um evento em `ticket_eventos` na mesma transação.
3. WHEN a analista registra um contato THEN `registrar_contato` SHALL gravar `conferir_ate` igual à data do contato em São Paulo mais 2 dias úteis, por `somar_dias_uteis` (contato em 19/11/2026 dá 24/11/2026).
4. IF o ticket não está `aberto` THEN `registrar_contato` SHALL recusar com "Ticket não encontrado ou não está aberto.".
5. IF o canal não é `whatsapp`, `telefone` ou `outro` THEN `registrar_contato` SHALL recusar com "Canal inválido".
6. WHEN a analista fecha um ticket THEN `fechar_ticket` SHALL mudar o status para `fechado`, gravar autor e motivo e criar o evento na mesma transação.
7. IF o motivo de fechamento não é um dos aceitos THEN `fechar_ticket` SHALL recusar com "Motivo inválido".
8. IF quem chama `registrar_contato` ou `fechar_ticket` não está ativo na equipe THEN a função SHALL recusar com "Acesso restrito à equipe de CX.".
9. The banco SHALL recusar `insert`, `update`, `delete` e `truncate` do papel `authenticated` em `tickets` e `ticket_eventos`.

**Independent Test**: Dois analistas registram contato no mesmo ticket: o primeiro grava com o próprio e-mail, o segundo recebe erro e nada é sobrescrito.

---

### P2: Admin gerencia a equipe

**User Story**: Como admin, quero incluir, alterar e desativar pessoas pela tela Equipe, para não depender de quem tem acesso ao Supabase.

**Why P2**: A equipe inicial foi cadastrada uma vez pelo SQL Editor; a tela cobre as mudanças depois disso.

**Acceptance Criteria**:

1. WHEN um admin inclui uma pessoa THEN o banco SHALL gravar `adicionado_por` com o e-mail do JWT.
2. WHEN um admin altera uma pessoa THEN o banco SHALL gravar `alterado_por` com o e-mail do JWT.
3. WHEN um e-mail é gravado na `equipe` THEN o banco SHALL convertê-lo para minúsculas.
4. IF o e-mail não termina em `@mevbrasil.com` THEN o banco SHALL recusar a linha.
5. IF uma alteração troca o e-mail de uma linha THEN o banco SHALL recusar com "Não é possível trocar o e-mail. Desative e adicione de novo.".
6. IF uma alteração deixaria a equipe sem admin ativo THEN o banco SHALL recusar com "A equipe precisa de pelo menos um admin ativo.".
7. IF um analista tenta incluir ou alterar uma pessoa THEN o banco SHALL recusar.
8. The banco SHALL recusar `delete` em `equipe` para qualquer usuário do app.

**Independent Test**: Um analista tenta se promover a admin pela API e recebe erro; um admin desativa outra pessoa e `alterado_por` fica com o e-mail dele.

---

### P2: Admin mantém os feriados

**User Story**: Como admin, quero editar feriados e recesso, para que os prazos não contem dia em que ninguém trabalha.

**Why P2**: A lista inicial já cobre 2026 e 2027; a edição só é necessária quando o calendário muda.

**Acceptance Criteria**:

1. WHEN um admin inclui, altera ou exclui um feriado THEN o banco SHALL aceitar a mudança.
2. IF um analista tenta incluir, alterar ou excluir um feriado THEN o banco SHALL recusar.
3. The `somar_dias_uteis` SHALL pular sábados, domingos e as datas da tabela `feriados`, inclusive as do tipo `recesso`.

**Independent Test**: `somar_dias_uteis('2026-11-19', 2)` devolve 24/11/2026 (20/11 é feriado).

---

## Edge Cases

- WHEN dois analistas registram contato no mesmo ticket ao mesmo tempo THEN o segundo SHALL receber erro em vez de sobrescrever (critério 4 da segunda história).
- IF a líder da turma no Notion não está ativa na equipe THEN a fila SHALL mostrar o ticket com o selo "líder inativa" (ver [fila-dados-reais](../fila-dados-reais/spec.md)).

---

## Requirement Traceability

| Requirement ID | Story | Phase | Status |
| --- | --- | --- | --- |
| ACESSO-01 | P1: Só a equipe entra, critério 1 | Google OAuth | Implementing |
| ACESSO-02 | P1: Só a equipe entra, critério 2 | App | Implementing |
| ACESSO-03 | P1: Só a equipe entra, critérios 3 a 5 | Banco (RLS) | Implementing |
| ACESSO-04 | P1: Contato e fechamento, critérios 1 a 5 e 8 | Banco (`registrar_contato`) | Implementing |
| ACESSO-05 | P1: Contato e fechamento, critérios 6 e 7 | Banco (`fechar_ticket`) | Implementing |
| ACESSO-06 | P1: Contato e fechamento, critério 9 | Banco (RLS e grants) | Implementing |
| ACESSO-07 | P2: Admin gerencia a equipe | Banco (trigger e RLS) e app (tela Equipe) | Implementing |
| ACESSO-08 | P2: Admin mantém os feriados | Banco e app (tela Feriados) | Implementing |

**Coverage:** 8 requisitos. Construídos antes desta estrutura, sem `tasks.md` nem `proofs.md`. A prova que existe é o teste de 17/11: o SQL rodou no banco numa transação desfeita, com tickets provisórios, e todas as checagens passaram (sem login não lê nada; @mevbrasil.com fora da equipe não lê nem grava; analista não inclui ninguém, não se promove, não altera tickets direto nem faz TRUNCATE; contato e fechamento gravam o autor certo e o histórico; o último admin não sai).

---

## Sources

- Doc "Fila CX: controle de acesso" (Claude Docs, 17/11/2026) - modelo de acesso, regras por tabela e funções.
- [`src/supabase/acesso-fila-cx.sql`](../../../src/supabase/acesso-fila-cx.sql) - Parte A (equipe, funções, feriados) e Parte B (RLS de tickets e eventos, `registrar_contato`, `fechar_ticket`).
- Call com a Carol (16/11/2026) - prazos, recesso e "mandei mais uma mensagem".
- Respostas do Felipe (26/11/2026) - dona = líder do Notion; `turmas` e `coberturas` saem do banco.
- [`docs/lovable/prompts-fase2.md`](../../../docs/lovable/prompts-fase2.md) - prompts 6 a 8, que ligam o app a estas regras.
- [AD-002](../../STATE.md) - decisão de acesso e gravação.

---

## Success Criteria

- [ ] Uma conta @mevbrasil.com fora da equipe não vê nenhum ticket nem registra contato (teste refeito com as tabelas reais).
- [ ] Nenhum ticket `contatado` tem `contatado_por` diferente de um e-mail ativo da equipe.
