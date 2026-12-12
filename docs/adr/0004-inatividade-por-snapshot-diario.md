# 0004. Inatividade medida por retrato diário da LearnWorlds

- **Status:** Aceito
- **Data:** 2026-11-24
- **Quem decidiu:** João (proposta ao Felipe para o pipeline)

## Contexto

Os motivos "14 dias sem estudar" e "30 dias sem estudar" precisam da data da última atividade. A API da LearnWorlds devolve o status e o percentual de cada aula, mas não a data em que a aula foi vista. O `last_login` também não serve: uma sessão aberta no celular pode passar semanas sem novo login.

## Decisão

Guardar todo dia um retrato do progresso de cada aluno ativo. A última atividade é o último dia em que `time_on_course` ou `completed_units` mudou.

## Consequências

- O histórico só existe a partir do primeiro retrato: não dá para calcular inatividade para trás.
- Um dia sem carga vira um dia sem informação, não um dia de inatividade.
- A data em que a gravação de uma mentoria ficou disponível também sai do retrato (primeiro dia em que ela aparece).
- Custo: cerca de 2 chamadas por aluno por dia. **A CONFIRMAR** o limite de requisições da conta.

Detalhes e armadilhas da API: [`docs/integracoes/learnworlds.md`](../integracoes/learnworlds.md).

## Alternativas consideradas

- **`last_login`:** subestima a atividade (sessão longa no celular).
- **Data de conclusão por aula:** a API não fornece.
