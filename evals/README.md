# Evals da mensagem

Testes de qualidade do rascunho de WhatsApp. Cada caso é a situação de um aluno (sem nome, telefone nem e-mail); o script gera a mensagem em um ou mais modelos e roda as checagens automáticas.

Há duas gerações de eval:

- **v4 (em produção desde 03/12):** casos com fatos estruturados e plano esperado. O planejador (`src/n8n/rascunho/planejador.js`) monta o plano, o modelo escreve com o prompt de voz e os guardrails (`guardrails.js`) conferem. O eval usa os mesmos arquivos JS do n8n. Um juiz LLM anota o que regra em código não pega. Arquitetura: [`.specs/features/rascunho-guardrails/design.md`](../.specs/features/rascunho-guardrails/design.md) e [ADR 0006](../docs/adr/0006-planejador-voz-guardrails.md).
- **v3 (prompt único, até 03/12):** cada caso é o texto de entrada pronto e o prompt tem todas as regras.

## Arquivos

### v4

| Arquivo | O que é |
|---|---|
| `prompt_voz_v4.md` | **Prompt de voz em produção** desde 03/12 (a versão vem de `CONFIG.PROMPT_VERSAO` em `src/n8n/rascunho/rascunho.js`) |
| `prompt_voz_v1.md` a `prompt_voz_v3.md` | Versões comparadas no eval de 03/12 |
| `prompt_juiz_v1.md` | Prompt do juiz: um pedido, sem cobrança, fiel ao plano, uso do formulário, soa como gente |
| `casos_v4.json` | 26 casos: os 22 de `casos_v3.json` com fatos estruturados e plano esperado, mais N1 a N4 (falta no Encontro de Abertura e onboarding com 3 faltas), tirados de tickets reais de 03/12 sem dado pessoal e com perfil fictício |
| `gerar_v4.py` | Planeja, gera, roda os guardrails e repete com o que falhou (até 3 tentativas, como em produção) |
| `juiz_v4.py` | Roda o juiz sobre uma saída do `gerar_v4.py` |

### v3

| Arquivo | O que é |
|---|---|
| `prompt_v3_2.md` | Prompt em produção de 03/12 até a v4, no mesmo dia: onboarding não concluído, um pedido principal e líder da turma |
| `prompt_v3_1.md` | Em produção de 02 a 03/12 ([ADR 0003](../docs/adr/0003-modelo-gpt-6-luna.md)) |
| `prompt_v3.md` | Primeira versão avaliada, pela Carol em 25/11 |
| `casos_v3.json` | 24 casos (22 geram rascunho, pelo campo `regra_v3`), turmas NCL67 a NCL71. Os 18 primeiros têm fatos de 23 e 24/11/2026; O1 a O5 (onboarding não concluído) e P1 (mentoria em até 3 dias) são fictícios, de 03/12/2026 |
| `gerar_v3.py` | Gera as mensagens, roda as checagens e monta a comparação às cegas |
| `mensagens_v3_manual.py` | Mensagens de referência escritas à mão, com as mesmas checagens |

As checagens do `gerar_v3.py` são as 12 que rodavam em produção até a v3.2, na função `checar_rascunho` do banco ([cópia](../src/supabase/checar_rascunho.sql)); regras explicadas em [`.specs/features/rascunho-ia/design.md`](../.specs/features/rascunho-ia/design.md#checagens-automáticas). A regra 12 (falta ainda não confirmada) usa a entrada do caso, por isso `checar` recebe a mensagem e a entrada. Se mudar uma, mude a outra.

## Como rodar

Precisa de Python 3.12 e [uv](https://docs.astral.sh/uv/). A chave fica em `OPENAI_API_KEY` ou em `~/.openai_credenciais.env` (para Claude, `ANTHROPIC_API_KEY` ou `~/.anthropic_credenciais.env`). O `gerar_v4.py` roda o JavaScript pelo `osascript` do macOS, sem precisar de Node.

v4, configuração de produção (`--prompt voz_v4` é o padrão; `--casos D3,O4` roda só alguns):

```bash
uv run --python 3.12 --with openai evals/gerar_v4.py gpt-6-luna --esforco high
```

v4, comparar com Claude:

```bash
uv run --python 3.12 --with openai --with anthropic evals/gerar_v4.py gpt-6-luna claude-haiku-5-5
```

Juiz sobre uma saída (use um modelo diferente do escritor):

```bash
uv run --python 3.12 --with openai evals/juiz_v4.py evals/mensagens_v4_voz_v4_gpt-6-luna_saida.json --juiz gpt-6.2-sol
```

v3, configuração de produção até a v3.2:

```bash
uv run --python 3.12 --with openai evals/gerar_v3.py gpt-6-luna --prompt v3_2 --esforco high
```

Comparar dois modelos às cegas:

```bash
uv run --python 3.12 --with openai evals/gerar_v3.py MODELO_A MODELO_B --prompt v3_2
```

Simular a produção, com nova tentativa quando a checagem falha:

```bash
uv run --python 3.12 --with openai evals/gerar_v3.py gpt-6-luna --prompt v3_2 --tentativas 3
```

Listar os modelos que a chave enxerga:

```bash
uv run --python 3.12 --with openai evals/gerar_v3.py --listar openai
```

## Saídas

Os arquivos `*_saida.json` e `*_saida_juiz.json` ficam fora do Git (`.gitignore`): são resultados de rodadas e o gabarito da comparação às cegas, que não pode ir para quem avalia.

## Resultados até agora

| Data | Prompt | Modelo | Resultado |
|---|---|---|---|
| 25/11 | v3 | `gpt-6-luna` (padrão) | 16/16 nas checagens; US$ 0,00035 e 4,6 s por mensagem |
| 25/11 | v3 | `gpt-6-luna` (high) × `gpt-6.2-sol` | Carol, às cegas: 6 "Certo" cada; preferência 5 Sol × 2 Luna |
| 26/11 | v3.1 | `gpt-6-luna` (high) | Escolhido para produção, sem nova avaliação às cegas |
| 03/12 | v3.2 | `gpt-6-luna` (high) | 22/22 nas checagens em 2 rodadas; regras novas (próxima mentoria, líder da turma, gênero, datas repetidas) conferidas à mão. Ainda sem revisão da Carol |
| 03/12 | v3.2 × voz v1 a v4 | `gpt-6-luna` (high), juiz `gpt-6.2-sol` | Juiz, 22 casos: v3.2 com 3 aprovadas, 4 com ressalva e 15 reprovadas (10 soam como cobrança); voz v4 com 7, 15 e 0, nenhuma cobrança. Com os 26 casos: 14, 10 e 2. Uma rodada por versão; o juiz ainda não foi calibrado com a Carol. Detalhes no [design](../.specs/features/rascunho-guardrails/design.md#resultados-0312) |
| 03/12 | voz v4 | `gpt-6-luna` (high) | Em produção no n8n. Guardrails: 7 de 26 textos bloqueados na 1ª tentativa e corrigidos com o que falhou; nenhum reprovado no fim |
