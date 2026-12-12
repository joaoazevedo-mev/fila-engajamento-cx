# ticket_verde_v1: resultado dos testes (04/12/2026)

Tudo rodou no banco de produção dentro de um bloco `do` que termina em `raise exception`, ou seja, numa transação desfeita. Nada ficou gravado, exceto a migração aplicada depois, com a chave desligada.

## Regressão

| Checagem | Resultado |
|---|---|
| Mart de 04/12 com a migração e a chave **desligada** × funções antigas (61 alunos) | 0 diferenças |
| Mart de 04/12 com a chave **ligada** (04/12 fora de qualquer janela) | 0 diferenças |
| Reverter: funções restauradas do backup × definições originais (md5) | idênticas |

## Datas da janela

| Mentoria | Abre (D-3 úteis) | Vence (D-1 útil) |
|---|---|---|
| 10/12 (qui) | 07/12 | 09/12 |
| 15/12 (ter) | 10/12 | 14/12 |
| 05/01/2027 | — | 21/12 (o recesso de 22/12 a 04/01 não conta como dia útil) |

## Cobertura da teoria (`lw_progresso_aula`, foto de 04/12)

Toda aula dos módulos 0 a 10 tem `modulo_n` nas três turmas (NCL67, NCL68 e NCL69). Ficam sem módulo só as seções "Aprofundamento" e "ENTREGA", que não são teoria de mentoria. Nenhuma aula tem `completed` com percentual abaixo de 90. Algumas têm percentual ≥ 90 sem `completed` (vídeos), que passam a contar como concluídas.

## Simulação com a chave ligada (07 a 16/12)

A foto de 04/12 foi reaproveitada como se fosse de cada dia, com o progresso parado e o lake parado. Por isso a inatividade cresce e alguns verdes viram amarelos. Na vida real os números tendem a ser menores, porque os alunos estudam.

| Dia | Verdes no mart | Verdes abertos | Prazo | Fechados `preventivo_expirou` |
|---|---|---|---|---|
| 07/12 | 8 (NCL68) | 8 | 09/12 | 0 |
| 08/12 | 6 | 0 | | 0 |
| 09/12 | 6 | 0 | | 0 |
| 10/12 | 22 (NCL67 8, NCL69 14) | 22 | 14/12 | 5 (NCL68) |
| 11/12 | 22 | 0 | | 0 |
| 14/12 | 12 | 0 | | 0 |
| 15/12 | 0 | 0 | | 11 |

Exemplo de texto do motivo: "4 de 9 aulas do Módulo 1 pendentes para a mentoria de 15/12".

Com a chave ligada e sem foto do dia, `checar_entradas` devolve o alerta "ticket verde suspenso hoje: sem foto do progresso de aulas de hoje".

## ticket_verde_v1_1: recesso (04/12/2026)

Também rodado em transação desfeita antes de aplicar.

| Checagem | Resultado |
|---|---|
| Mart de 04/12 com a chave desligada × versão v1 | 0 diferenças |
| Chave ligada, sem recesso no caminho: verdes em 07/12 e 10/12 | 8 e 22 (iguais à v1) |
| Recesso fictício em 08/12, mentoria de 10/12 (janela passa a 04/12 a 09/12): verdes em 07/12 | 0 (recesso no caminho) |
| Mesmo recesso fictício: verdes em 09/12 | 8 (recesso já passou) |
| Reverter v1_1 × função v1 (md5) | idênticas |

## ticket_verde_v1_2: teoria só com vídeo (06/12/2026)

Rodado em transação desfeita antes de aplicar, com a foto do progresso de 06/12 copiada para cada dia simulado.

| Checagem | Resultado |
|---|---|
| Mart de 06/12 com a chave desligada × v1_1 | 0 diferenças |
| Verdes em 07, 08, 10 e 11/12, v1_1 → v1_2 | 8, 7, 22, 22 → 8, 7, 22, 22 |
| Alunos que saem / entram no verde com a v1_2 | 0 / 0 (ninguém tinha só PDF ou e-book pendente nessas janelas) |
| Texto do motivo | muda o total, por exemplo "9 de 9 aulas do Módulo 3" passa a "7 de 7" |
| Função aplicada × função testada (md5) | idênticas |
| Reverter v1_2 × função v1_1 (md5) | idênticas |
