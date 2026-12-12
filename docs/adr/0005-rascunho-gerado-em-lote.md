# 0005. Rascunho gerado em lote no n8n, com a entrada montada no banco

- **Status:** Aceito
- **Data:** 2026-11-26
- **Quem decidiu:** João

## Contexto

O rascunho precisa estar pronto quando a líder abre a fila, e o texto que o modelo recebe precisa ser o mesmo formato testado nos evals. A chave da OpenAI não pode ficar no app.

## Decisão

- O n8n gera os rascunhos em lote logo depois da carga das 5h41, um por ticket aberto, e não no clique da analista.
- O texto de entrada é montado numa view do banco (`v_rascunho_entrada`), não no n8n, para dar para conferir exatamente o que o modelo recebeu.
- A tabela `rascunhos` é também a fila de pedidos do n8n.
- Cada texto passa por 10 checagens automáticas (as mesmas dos evals). Se falhar, o n8n gera de novo (**A CONFIRMAR** quantas vezes: o doc de 26/11 fala em 1 nova tentativa e as checagens dos evals, em até 2). **A CONFIRMAR** também onde as checagens rodam: a função `checar_rascunho` sugerida não entrou na migração `rascunhos_v1`. Se continuar falhando, o rascunho fica `reprovado` e a analista escreve a mensagem.
- "Nova versão" pela analista: no máximo 3 pedidos por ticket por dia.

## Consequências

- Abrir a fila não tem espera nem custo de chamada.
- O n8n precisa consultar pedidos a cada poucos minutos no horário de trabalho. Senão, "Nova versão" só fica pronta no dia seguinte.
- Mudar o formato da entrada é uma migration, não uma edição no n8n.
- Entrada e texto ficam guardados no banco. **Em aberto:** por quanto tempo (sugestão: 12 meses).

Detalhes: [`.specs/features/rascunho-ia/`](../../.specs/features/rascunho-ia/).

## Alternativas consideradas

- **Gerar no clique:** a analista esperaria alguns segundos em cada ticket, e a fila não teria nada pronto ao abrir.
- **Montar a entrada no n8n:** fica mais difícil conferir e testar o texto exato enviado ao modelo.
