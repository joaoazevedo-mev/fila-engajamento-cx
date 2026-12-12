# rascunhos_v1: resultado do teste (30/11/2026)

Rodado no banco de produção, numa transação desfeita no final (`rascunhos_v1.sql` + `rascunhos_v1_testes.sql` no mesmo comando).
Depois do teste: nenhum objeto `rascunhos*` ficou no banco e a tabela `tickets` continuou igual (16 abertos, 0 contatados, 33 fechados; mesmo hash antes e depois).

**28 de 28 casos OK.**

O que mudou desde a rodada de 26/11 (26 de 26):
- A `v_rascunho_entrada` ganhou o módulo da próxima mentoria ("(Módulo 3)", omitido no módulo 0, a Abertura) e a data de início da turma quando ela ainda não começou ("Turma NCL71, começa em 18/01/2027"), com join em `turmas_notion` (uma linha por turma). Casos novos: A10 e A11.
- Hoje não há ticket `contatado`. B9 e D1 passaram a usar qualquer ticket que não está aberto (contatado se houver, senão fechado).
- O relatório não imprime mais a entrada inteira, só as linhas de turma e de próxima mentoria (o resto traz o perfil do aluno).

Linhas geradas nesta rodada:
- NCL68: "Turma NCL68. Hoje: 30/11/2026." / "Próxima mentoria: 10/12, a mentoria Como prescrever (Módulo 3)."
- NCL69: "Turma NCL69, começa hoje. Hoje: 30/11/2026." / "Próxima mentoria: 30/11, a mentoria Abertura."

| Caso | O que confere |
|---|---|
| A1 | `criar_pedidos_rascunho` cria um pedido por ticket aberto (16 de 16) |
| A2 | Segunda chamada não duplica |
| A3 | `pegar_pedidos_rascunho` entrega os pedidos já como `gerando` |
| A4 | Pedido em geração não é entregue de novo |
| A5 | Entrada sem nome do aluno, sem telefone, com `[Nome]`, `[Líder]` e `{{PLATAFORMA}}` |
| A6 | Entrada sem objetivo de negócio |
| A10 | Próxima mentoria traz "(Módulo N)" quando o módulo é maior que 0 |
| A11 | Linha da turma mostra o início só se a turma ainda não começou |
| A7 | n8n grava o resultado (`pronto`) |
| A8 | Recusa dois rascunhos ativos no mesmo ticket |
| A9 | Recusa rascunho `pronto` sem texto |
| B1 | Analista da equipe lê os rascunhos |
| B2, B3 | Analista não grava nem altera direto na tabela |
| B4 | Analista não lê a view de entrada |
| B5 | Analista não chama funções do n8n |
| B6 | `pedir_rascunho` cria a versão 2 e descarta a anterior |
| B7 | Recusa pedido enquanto outro está sendo gerado |
| B8 | Limite de 3 pedidos por ticket por dia |
| B9 | Recusa ticket que não está aberto |
| B10 | `registrar_envio` grava o texto (sem espaços nas pontas) e quem enviou |
| B11 | Recusa nova versão depois do envio |
| B12 | Recusa envio vazio |
| B13 | Recusa envio de rascunho descartado |
| C1, C2 | E-mail fora da equipe não vê nem pede rascunho |
| C3, C4 | Sem login não lê a tabela nem chama funções |
| D1 | Pedido de ticket que deixou de estar aberto é descartado |
| D2 | A tabela `tickets` não mudou |

## Pontos para revisar na entrada

1. **Falta ainda não confirmada.** Num ticket da NCL68, o motivo diz "faltou à mentoria de 24/11", mas a presença está como "sem presença registrada até agora" (`confirmado = falso`). O prompt pode afirmar a falta antes de a presença manual chegar.
2. ~~**Próxima mentoria sem módulo.**~~ Resolvido em 30/11 (A10). O tema vem como está na `sinais_diarios` ("Acompanhar" na NCL67, "Como prescrever" na NCL68; os evals usavam "Como acompanhar"), e na Abertura sai "a mentoria Abertura".
3. **Motivo em linguagem interna.** Ex.: "risco de entrada: esperou 194 dias até a 1ª aula". Nos evals o motivo era escrito à mão. Vale rodar os evals com entradas reais antes de ligar para as líderes.
