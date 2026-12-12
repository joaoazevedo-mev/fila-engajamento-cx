# remover_rascunho_v3 · resultado do teste (10/12/2026)

Teste feito no Supabase de produção (`SEU_PROJETO`) dentro de um bloco `do` que termina com `raise exception`, ou seja, **tudo foi desfeito no fim** (conferido depois: view e as duas funções continuam lá, sem tabela de backup).

Sequência: migração → conferir que os 3 objetos sumiram → reverter → comparar com o estado de antes.

| Checagem | Resultado |
|---|---|
| Migração removeu `v_rascunho_entrada` e as duas `checar_rascunho` | ok |
| Definição da view igual à original depois do reverter | ok |
| Definição de `checar_rascunho(text, text)` igual à original | ok |
| Grants iguais (view: só `postgres` e `service_role`; funções: execute só `service_role`) | ok |
| Comentários iguais | ok |
| `checar_rascunho('Oi, [Nome] tudo bem?')` depois do reverter | `[]` (passou) |
| Tabela de backup apagada pelo reverter | ok |

## Por que é seguro remover

- Nenhuma função, view ou trigger do banco referencia os dois objetos (`pg_depend`, `prosrc`, `pg_views`).
- `workflow-rascunho.ts` (importado no n8n em 07/12) não chama nenhum dos dois; os guardrails rodam no nó do n8n.
- Todos os rascunhos gravados desde 03/12 são `voz_v4+regras_v1`; os 6 `v3_1` são todos de 03/12.
- `pg_stat_statements`: 10 chamadas via API a cada objeto desde o último reset, compatível só com o período da v3.

Limite: o workflow que está rodando na Railway não foi aberto; a conclusão usa o arquivo do repositório e os rascunhos gravados.
