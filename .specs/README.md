# Especificações por feature

Esta pasta segue a estrutura da skill [`tlc-spec-driven`](#a-skill): cada feature tem uma pasta em `features/` com o que foi pedido (`spec.md`), como foi feito (`design.md`, só quando há decisão de arquitetura) e as tarefas com o teste que prova cada uma (`tasks.md`). As decisões que valem para o projeto todo ficam em [`STATE.md`](STATE.md).

```
.specs/
├── STATE.md            decisões do projeto (AD-NNN) e ponto de parada da última sessão
└── features/
    └── <feature>/
        ├── spec.md     requisitos com ID e critérios de aceite (EARS)
        ├── design.md   arquitetura e componentes (features grandes)
        └── tasks.md    tarefas, checagens e a prova de cada uma
```

## Features

| Pasta | O que é | Estado |
| --- | --- | --- |
| [`controle-de-acesso/`](features/controle-de-acesso/spec.md) | Quem entra no app, papéis, RLS e gravação por RPC | Aplicado no banco; testado em 17/11 |
| [`fila-dados-reais/`](features/fila-dados-reais/spec.md) | Troca dos dados fictícios do app pelo banco real (prompts 6 a 8 do Lovable) | No ar desde 26/11 |
| [`rascunho-ia/`](features/rascunho-ia/spec.md) | Rascunho de WhatsApp gerado pela IA ([design](features/rascunho-ia/design.md)) | Migração testada (28 de 28) e aplicada em 30/11; fluxo do n8n no ar desde 02/12 |
| [`teste-efeito-contato/`](features/teste-efeito-contato/spec.md) | Teste com sorteio: contato aos 14 dias × contato adiado para 21 dias, para medir se o contato traz o aluno de volta | Spec novo (08/12), não aprovado; população: todas as turmas se for viável (turmas antigas dependem da fila e do tempo das líderes) |

## As três features acima são retroativas

Elas foram construídas antes desta estrutura. Os specs foram reescritos em 30/11/2026 no formato da skill a partir dos docs originais, do SQL e dos prompts do Lovable, sem acrescentar requisito novo. Por isso:

- **Não têm a linha `**Approved**:`.** A skill só aceita essa linha com as palavras de quem aprovou. Se a Carol ou o Tiago aprovarem um spec, a linha entra com a data e a frase dela ou dele.
- **Não têm `tasks.md`, `proofs.md` nem `verification.md`.** O trabalho já estava feito, e os testes que existem rodam no banco (`src/supabase/*_testes.sql`) ou no repositório do Lovable. Cada spec diz, em "Requirement Traceability", qual teste cobre cada requisito e o que ainda não tem teste.
- **Status dos requisitos:** `Implementing` = construído e testado fora do fluxo da skill; `Pending` = ainda não construído.
- As decisões em aberto estão na tabela "Assumptions & Open Questions" de cada spec, com `n` na última coluna.

## Feature nova

Daqui para frente, toda feature segue o fluxo da skill: Specify → (Design) → (Tasks) → Execute, com a profundidade conforme o tamanho.

1. Crie `features/<feature>/spec.md` antes do código, no template da skill: títulos de seção em inglês, texto em português, critérios em EARS (`WHEN … THEN o sistema SHALL …`).
2. Rode o validador antes de pedir aprovação (comando abaixo). Erro é para corrigir; aviso é para conferir.
3. Pergunte as decisões que são do usuário antes de apresentar o spec. A aprovação entra como `**Approved**: AAAA-MM-DD - user: "<palavras de quem aprovou>"`.
4. Uma decisão que vale para outras features vira um `AD-NNN` em `STATE.md` e um [ADR](../docs/adr/) com o mesmo número.
5. O PR da feature aponta para a pasta dela.

## A skill

[`tlc-spec-driven`](https://github.com/tech-leads-club/agent-skills/blob/main/packages/skills-catalog/skills/(development)/tlc-spec-driven/SKILL.md), versão 4.1.0, do Tech Lead's Club, sugerida pelo Tiago. Ela é de terceiros e traz scripts Python (só biblioteca padrão): leia o `SKILL.md` e os scripts antes de instalar.

Para validar um spec sem instalar a skill, clone o repositório dela fora deste projeto e rode, da raiz deste repo:

```bash
python3 <pasta-da-skill>/scripts/validate_spec.py <feature> --root .
```

## Spec ou ADR?

- **Spec:** o que uma feature faz e como.
- **AD-NNN e [ADR](../docs/adr/):** uma decisão que vale para o projeto todo e que alguém vai perguntar "por que foi assim?". O `AD-NNN` é o resumo que a skill lê; o ADR tem o contexto e as alternativas.
