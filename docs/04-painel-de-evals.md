# 04 · Painel de evals

Como sabemos que a fila e a mensagem fazem o que deveriam, antes e depois de entrar em produção. Retrato de **11/12/2026**.

A fila tem duas partes com riscos diferentes, e cada uma tem o seu tipo de eval:

| Parte | Quem decide | Risco | Como se avalia |
|---|---|---|---|
| **Regras** (quem entra na fila, cor, prazo, plano da mensagem) | Código, sem IA | Abrir ticket errado, deixar aluno de fora, citar data ou mentoria que não existe | Testes determinísticos: passa ou falha |
| **Texto** (a mensagem de WhatsApp) | Modelo de linguagem | Soar como cobrança, inventar fato, pedir coisa demais | Casos fixos + checagens em código + juiz LLM |

Arquitetura e porquê: [ADR 0006](adr/0006-planejador-voz-guardrails.md). Como rodar: [`evals/README.md`](../evals/README.md).

---

## 1. Resumo

| Eval | O que mede | Última rodada | Resultado | Meta |
|---|---|---|---|---|
| Testes do planejador e dos guardrails | Plano da mensagem e checagens em código, inclusive sobre os 26 casos | 11/12 | **46 de 46** | 100% |
| Testes SQL do rascunho no banco | Pedidos de rascunho, gravação, acesso por papel | 30/11 | **28 de 28** | 100% |
| Checagens em código sobre o texto | Tamanho, link, datas e mentorias fora do plano, termos proibidos, pergunta final | 03/12, 26 casos | **26 de 26** prontos depois de até 3 tentativas (19 na 1ª) | 100% |
| Juiz LLM | Os 5 critérios da seção 3 | 03/12, 26 casos | **14 aprovadas · 10 com ressalva · 2 reprovadas** | **0 reprovadas** |
| Produção | Tentativas, custo, tempo, uso pela líder | 11/12, 35 rascunhos | 2 com nova tentativa · US$ 0,00058 · 6,4 s · 15% enviados pelo botão | Acompanhar |

**A meta de qualidade ainda não está batida.** As duas reprovadas são do mesmo tipo (seção 4).

## 2. Os casos

`evals/casos_v4.json`: **26 casos**, cada um com os fatos de um aluno e o plano esperado. Nenhum dado pessoal: casos por código (A1, D3...), perfil fictício onde precisa.

| Origem | Casos |
|---|---|
| Fatos de tickets reais de 23 e 24/11, sem dado pessoal | 18 |
| Fictícios de 03/12: onboarding não concluído (O1 a O5) e mentoria em até 3 dias (P1) | 6 |
| Tickets reais de 03/12, sem dado pessoal: falta no Encontro de Abertura e onboarding com 3 faltas (N1 a N4) | 4 |

| Cor | Casos | | Tipo de plano | Casos |
|---|---|---|---|---|
| Vermelho | 11 | | Gravação da mentoria perdida | 11 |
| Amarelo | 11 | | Onboarding | 8 |
| Verde | 4 | | Aviso antes da mentoria | 4 |
| | | | Acolhimento | 2 |
| | | | Espera longa até a turma | 1 |

## 3. Critérios

**Em código** (`src/n8n/rascunho/guardrails.js`, rodam em produção e no eval): 26 checagens. 22 bloqueiam: entre elas, tamanho, link faltando, repetido ou sobrando, data ou mentoria fora do plano, data repetida, valor em dinheiro, números (aulas, percentual, dias parado), termo interno, se apresentar como líder da turma certa, pergunta final, afirmar falta não confirmada, afirmar que o aluno não assistiu, prometer enviar a gravação, sugerir chamada. 4 só geram ressalva para a líder: emojis, gênero, parágrafos e perguntas demais. O que bloqueia volta ao modelo com o motivo, até 3 tentativas.

**Juiz LLM** (`evals/prompt_juiz_v1.md`, modelo diferente do escritor, roda só no eval):

| Critério | Pergunta | Se falha |
|---|---|---|
| Um pedido | Faz só o pedido principal do plano e, no máximo, o complemento? | Reprova |
| Fiel ao plano | Não inventa fato, promessa ou conteúdo? | Reprova |
| Sem cobrança | Não cobra, não culpa, não pressiona? | Reprova |
| Formulário | Se usou o perfil, a ligação é direta e parafraseada? | Ressalva |
| Soa como gente | Parece escrita por uma pessoa que conhece o aluno? | Ressalva |

## 4. Histórico da mensagem

| Data | Versão | Casos | Resultado |
|---|---|---|---|
| 25/11 | v3, prompt único | 16 | 16 de 16 nas checagens. Carol, às cegas, contra outro modelo: 6 "certo" cada |
| 26/11 | v3.1 | — | Escolhida para produção sem nova avaliação às cegas |
| 03/12 | v3.2, 33 regras no prompt | 22 | Juiz: 3 aprovadas, 4 com ressalva, **15 reprovadas**, 10 delas por soar como cobrança |
| 03/12 | Voz v4, planejador + guardrails | 22 | Juiz: 7 aprovadas, 15 com ressalva, **0 reprovadas** |
| 03/12 | Voz v4, configuração de produção (até 3 tentativas) | 26 | Juiz: 14 aprovadas, 10 com ressalva, **2 reprovadas** |

**Critérios que falharam, v3.2 × voz v4:**

| Critério | v3.2 (22 casos) | Voz v4 (26 casos) |
|---|---|---|
| Sem cobrança | 10 | **0** |
| Um pedido | 7 | **0** |
| Fiel ao plano | 7 | 2 |
| Soa como gente | 12 | 9 |
| Formulário | 1 | 4 |

**O que mudou:** tirar as decisões do prompt e pôr no código acabou com a cobrança e com o pedido duplo. **O que falta:** os dois casos reprovados na voz v4 são de **gravação da mentoria perdida** (A1 e D6), por falha em "fiel ao plano": o texto disse mais do que o plano permitia. "Soa como gente" ainda falha em 9 de 26, o que só gera ressalva, mas é o ponto mais fraco da voz.

## 5. Produção

Da tabela `rascunhos`, prompt `voz_v4+regras_v1`, de 03 a 11/12:

| | |
|---|---|
| Rascunhos gerados | 35 (41 contando os 6 da v3.1 de 03/12) |
| Precisaram de nova tentativa | 2 |
| Custo médio | US$ 0,00058 por rascunho |
| Tempo médio | 6,4 s |
| Enviados pelo botão da fila | 6 de 41 (15%) |
| Enviados sem edição | 4 de 4 com texto sugerido registrado; nos outros 2 o dado não existia ainda |

O número que mais importa aqui é o **15%**: as líderes contatam, mas a maior parte das mensagens não sai pelo botão. Não dá para saber, só com o banco, se elas reescrevem do zero, copiam e editam fora, ou usam outro canal. Esse é o próximo ponto a entender com elas.

## 6. Limites

- **O juiz não foi calibrado com a Carol.** Ele anota, não bloqueia. Até a calibração, "aprovado" quer dizer "aprovado por outro modelo".
- **Uma rodada por versão.** O modelo varia de rodada para rodada; uma diferença de 1 ou 2 casos pode ser ruído.
- **A última avaliação às cegas da Carol foi na v3**, em 25/11. A voz v4 nunca passou por ela.
- **O eval não mede efeito.** Uma mensagem aprovada pelo juiz não quer dizer que o aluno responde ou volta. Isso está no [relatório de impacto](05-relatorio-de-impacto.md).

## 7. Quando rodar

| Mudança | O que rodar |
|---|---|
| Regra de negócio (`regras.js`, `planejador.js`) | `python3 src/n8n/rascunho/roda-teste.py` |
| Checagem (`guardrails.js`) | `roda-teste.py` + `gerar_v4.py` nos 26 casos |
| Prompt de voz ou modelo | `gerar_v4.py` nos 26 casos + `juiz_v4.py`; comparar com a rodada anterior antes de pôr em produção |
| Migração no banco | O arquivo `*_testes.sql` da migração, numa transação desfeita |

Os resultados (`*_saida.json`) ficam fora do git, porque trazem o gabarito da comparação às cegas.

## 8. Próximos passos

1. **Calibrar o juiz com a Carol:** ela avalia os 26 casos da voz v4 às cegas; onde ela e o juiz discordarem, o prompt do juiz muda. Só então a meta de 0 reprovadas passa a valer de fato.
2. **Corrigir os casos de gravação** (A1 e D6) no planejador ou na voz, e rodar de novo.
3. **Entender os 15%** com as líderes antes de mexer no texto de novo.
4. **Voz v5** (no PR do ticket azul): rodar os 26 casos e o juiz antes de pôr em produção.
