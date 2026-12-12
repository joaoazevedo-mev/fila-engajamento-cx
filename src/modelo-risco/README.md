# Modelo de risco de pausa — modo paralelo

O que é: uma regressão logística (`pausa30-logit-v1`) que estima, para cada aluno do
MevClinic nos primeiros 11 meses, a chance de ele ficar **30 dias seguidos parado** a partir
de hoje. Roda **em paralelo** à fila: grava uma nota por aluno por dia em
`public.risco_modelo_diario` e **não cria, muda nem reordena ticket nenhum**.

Por que paralelo: no teste fora da amostra (treino até 23/02/2026, teste abr–out/2026) o
modelo teve AUC 0,79 contra 0,73 da regra dos 14 dias e, com o mesmo número de contatos,
acertou uns 5 pontos a mais e chegou ~5 dias antes. Isso é **previsão**, não efeito do
contato: o modelo não diz se ligar para o aluno muda o desfecho. O modo paralelo serve
para ver se o ganho se mantém com dados que o modelo nunca viu, antes de mexer na fila.

## Arquivos

| Arquivo | Para quê |
|---|---|
| `extrair.sql` | Consulta no Athena: histórico compacto por aluno (um texto por coluna). |
| `variaveis.py` | Quem entra no modelo, dias parado, as 28 variáveis e o rótulo. Só Python padrão. |
| `treinar.py` | Monta a base semanal, valida no período de teste e congela o modelo em JSON. |
| `modelo_v1.json` | O modelo congelado (coeficientes, médias, escalas, números da validação). |
| `pontuar.py` | Lê a extração do dia, aplica o modelo e escreve o `insert` para o Supabase. |
| `../supabase/risco_modelo_v1.sql` | Tabela `risco_modelo_diario` e visão `v_risco_modelo_paralelo`. |
| `../supabase/risco_modelo_v1_reverter.sql` | Desfaz as duas. |

## Quem entra

Aluno com início no Clinic há no máximo 330 dias, não suspenso e com menos de 30 dias
parado. Depois de 330 dias o abandono salta (fim da formação) e o modelo não foi feito
para isso. "Parado" = dias desde o último dia com `is_active_day` em
`fct_learnworlds_access_daily` (que **conta login** — a regra da V1 diz que login não
conta; a diferença não foi conferida no dbt).

A população da fila (`sinais_diarios`) é menor e diferente: em 08/12/2026 eram 61 alunos
na fila e 255 pontuados; 54 em comum. A fila inclui suspensos e alunos com mais de 30
dias parado ou fora dos 11 meses, que o modelo deixa de fora.

## Rodar no dia a dia

A rotina agendada `risco-modelo-paralelo` (Claude no Mac do João) faz:

1. roda `extrair.sql` no Athena (MCP do data lake) e salva o resultado como
   `{"columns": [...], "rows": [...]}` numa pasta temporária;
2. `python3 -I pontuar.py modelo_v1.json AAAA-MM-DD /tmp/.../carga.sql /tmp/.../extracao.json`;
3. executa o `insert` no Supabase (projeto da fila) e confere a contagem do dia.

O `insert` usa `on conflict ... do update`: rodar de novo no mesmo dia só sobrescreve.

**Nunca** salvar a extração nem o `.sql` de carga no repositório: têm dado de aluno.
O `.gitignore` desta pasta bloqueia os nomes usados.

A extração do dia vem ordenada por `user_id` e hoje cabe abaixo do limite de 1000 linhas
do MCP (386 em 08/12/2026). Se passar de 1000, paginar com `OFFSET` e passar todas as
páginas para o `pontuar.py`.

## Treinar de novo

A extração de treino é a mesma consulta **sem** o filtro de 331 dias (todos os alunos
desde 2024), paginada:

```bash
uv run --python 3.12 --with scikit-learn python -I treinar.py modelo_v2.json pagina1.json pagina2.json
```

O script confere que a conta em Python puro dá a mesma probabilidade do scikit-learn.
Um modelo novo ganha `versao` nova; as duas versões podem conviver na tabela.

## Como ler o resultado

`v_risco_modelo_paralelo` põe lado a lado, por dia, o que a regra faria (14+ dias parado)
e o que o modelo faria com **o mesmo número de contatos** (os de maior nota). O desfecho
(ficou 30 dias parado ou não) só fecha 30 dias depois; a primeira leitura justa sai em
fevereiro de 2027, descontado o recesso de 22/12 a 04/01.
