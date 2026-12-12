# 05 · Relatório de impacto

O que a fila já mudou, o que ainda não dá para afirmar e quanto ela pode valer. Retrato de **11/12/2026**, 12 dias úteis depois de a fila entrar na rotina das três líderes (26/11). Indicadores e metas: [contrato de sucesso](02-contrato-de-sucesso.md).

> **Leitura curta.** A adoção está quase na meta (88% de contato no prazo nas duas últimas semanas, meta de 90%). A retomada dá um sinal bom, mas com poucos casos para concluir. O efeito no churn ainda não é mensurável e só amadurece em março. O valor financeiro abaixo é **teto estimado**, não economia comprovada.

**Valores em reais.** Os reais deste relatório estão multiplicados por um fator de confidencialidade, o mesmo do README, do deck da banca e da planilha de ROI; percentuais, contagens, ROI e payback não mudam com o fator.

---

## 1. Resumo

| Tipo | Indicador | Linha de base | Meta | Medido em 11/12 |
|---|---|---|---|---|
| Resultado | Retomada em 14 dias após o sinal de 14 dias parado | 52% | 60% | Sinal positivo, amostra pequena (seção 3) |
| Resultado | Perda líquida mensal com cancelamentos | R$ 185 mil/mês | −R$ 36 mil/mês no 1º tri/2027 | Ainda não mensurável (seção 4) |
| Adoção | Tickets contatados no prazo da cor | Não havia registro | 90% | **88,4%** (38 de 43) desde 30/11 |
| Qualidade | Mensagens do eval reprovadas pelo juiz | Não havia IA | 0 | **2 de 26** na voz v4 em configuração de produção (a v3.2 tinha 15 de 22) |
| Operação | Custo e tempo por rascunho | Escrita manual | Acompanhar | **US$ 0,00058** e **6,4 s** (média de 35 em produção) |
| Proteção | Alunos com mais de um ticket aberto | — | 0 | **0** |
| Proteção | Horas do CX em engajamento | ~4 h/semana | Manter em até ~4 h/semana | Sem medição nova desde o shadowing |

## 2. Adoção: o CX passou a registrar e a responder no prazo

Antes da fila, **nenhum contato de engajamento ficava registrado**. Agora cada contato tem data, autora, canal e desfecho.

| | Semana de 30/11 | Semana de 07/12 (em andamento) | Desde 30/11 |
|---|---|---|---|
| Tickets abertos | 26 | 28 | 54 |
| Contatados no prazo da cor | 21 de 24 (87,5%) | 17 de 19 (89,5%) | **38 de 43 (88,4%)** |

- **Régua:** `public.v_kpi_prazo`. Contato registrado até o prazo, sobre os tickets com prazo vencido ou contato feito; tickets que fecharam sozinhos antes do prazo (o aluno voltou, por exemplo) não contam.
- **Evolução:** 62,5% no hotseat de 03/12 → 88,4%. Contando desde o piloto de novembro, antes de as três líderes usarem a fila todo dia, são 49 de 66 (74%).
- **Todas as três líderes** registram contato. Em 08/12, o contato no prazo variava de 73% a 100% entre elas.
- **Desfecho:** dos 38 tickets contatados e já fechados, 30 tiveram resposta do aluno e 8 fecharam depois de uma mensagem extra sem resposta. O desfecho é o que a líder registra; em pelo menos dois casos o registro não bateu com a conversa no DigiSac.
- **Proteção:** nenhum aluno com dois tickets abertos em 11/12.

**Rascunho com IA ainda pouco usado.** De 41 rascunhos gerados desde 03/12, **6 (15%)** foram enviados pelo botão da fila. As líderes estão contatando, mas escrevendo por fora ou editando muito. Entender por quê é o próximo ponto (seção 6).

## 3. Retomada: sinal coerente, sem prova ainda

Mesma régua nos dois grupos: **sinal** = aluno chega a 14 dias sem estudar; **retomada** = pelo menos um dia de estudo nos 14 dias seguintes. Faixas de 95% (Wilson).

| Grupo | Retomada | Faixa de 95% |
|---|---|---|
| Turmas sem fila (CLI46 a CLI66) | 55,6% | 53% a 58% |
| NCL antes do primeiro contato | 64% | 35% a 85% |
| NCL com contato da fila | 100% | 61% a 100% |

- Os poucos sinais com contato que já tiveram desfecho voltaram todos, mas a faixa ainda cruza a meta de 60%. **Não dá para dizer que a fila aumentou a retomada.** Dá para dizer que o sinal é coerente com a hipótese.
- Com cerca de 30 sinais com desfecho a faixa fica estreita o bastante para comparar. Com o recesso, isso deve acontecer no **fim de janeiro de 2027**.
- **Viés:** as NCL são um produto novo e a fila começou junto com elas; a comparação NCL × CLI mistura produto, época e fila.

**Retomada histórica por tempo parado** (coorte de 495 alunos): 65% com 7 dias, 52% com 14, 31% com 30. É a base das cores: 14 dias é amarelo, 30 dias já é vermelho.

## 4. Churn: cedo demais para medir

- **Churn até o 60º dia de turma:** 9,5% na NCL67, a única turma com fila que já passou de 60 dias, contra 10,3% na média das turmas sem fila. Turma a turma, as sem fila foram de 3,2% a 20,7%; uma turma sozinha cai em qualquer ponto dessa faixa por acaso. **Não é evidência de efeito.**
- A meta de −R$ 36 mil/mês amadurece cerca de 108 dias depois de a fila entrar no ar, por isso a leitura é no fim de março de 2027.
- Cerca de 4 em cada 10 perdas das turmas sem fila aconteceram antes do sinal de 14 dias (31% antes de a turma começar). A inatividade sozinha não alcança essas perdas; os sinais de entrada e de onboarding, e o ticket azul para quem espera muito pela turma, existem para isso.

## 5. Quanto pode valer

### Conta do teto

Valor de uma retomada a mais = diferença de perda entre quem não volta e quem volta (21,5% × 8,8%, 12,7 p.p., faixa de 5,7 a 19,7) × perda por caso de churn (R$ 36 mil, dez/25 a nov/26). Em torno de **8 retomadas a mais por mês** batem a meta de −R$ 36 mil/mês.

É **teto** porque vem de correlação: quem volta a estudar já perdia menos matrícula por outros motivos. Limite da conta: a diferença de perdidos soma churn, reembolso e abandono, e o valor em reais é o do churn, a única saída com valor no dashboard. O teto supõe que cada perdido a menos vale um churn.

### Quanto da meta cada cenário cobre

Sinais de 14 dias por mês (0,23 por aluno, medido na fila) × ganho de retomada sobre o histórico × valor de cada retomada.

| Ganho de retomada sobre o histórico | Fila de hoje (61 alunos) | Fila 2× (NCL70 e NCL71 em janeiro) | Fila 3,3× |
|---|---|---|---|
| +5 p.p. | ~9% da meta | ~18% | ~29% |
| +10 p.p. | ~18% | ~35% | ~59% |
| +20 p.p. | ~36% | ~70% | ~117% (passa a meta) |

**Na escala de hoje, a retomada sozinha não fecha a meta.** Ela depende de a fila crescer com as turmas de 2027 e de os sinais de entrada e onboarding funcionarem.

### ROI

[Planilha de ROI](https://docs.google.com/spreadsheets/d/1NiCuVNdzI0xFXIdZL3jVbWANBodFCU3d0pHkyIxL_qs), projeção de jan a dez/2027:

| | |
|---|---|
| Investimento | ~46 h de construção (João: discovery 6 h + 6 h/semana × 6 semanas; Tiago: 4 h) e um mês de Lovable |
| Custo de operar | 8 h/mês de manutenção; IA, Supabase e n8n somam centavos (US$ 0,00058 por rascunho) |
| Fora da conta | Horas do Felipe (embarcado, sem custo para o projeto); tempo das líderes (já faziam engajamento) |
| **ROI no período** | **551%** com a adoção medida (84%); 287% com adoção de 50%; 596% com 90% |
| **Payback** | **3º mês** |

**O que sustenta esse ROI, e onde ele é frágil.** O ganho usa 60% de retomada (a meta, ainda não medida) contra 52% do histórico, e supõe que **metade** da diferença de perdidos entre quem volta e quem não volta é efeito da retomada (captura de 50%, hipótese). Se a retomada ficar no histórico, o ROI é negativo. O número que vai decidir é a leitura de retomada de janeiro.

## 6. O que a IA mudou dentro do projeto

| Versão | Desenho | Resultado no eval com juiz |
|---|---|---|
| Prompts v1 a v3.2 | Um prompt decidia o que dizer e escrevia; chegou a 33 regras | v3.2, 22 casos: 15 reprovadas, 10 soavam como cobrança |
| Voz v4 (em produção desde 03/12) | O planejador em código decide o conteúdo; o modelo só escreve, com um prompt curto; guardrails em código conferem e mandam refazer até 3 vezes | 22 casos: **0** reprovadas. 26 casos, como em produção: **2** reprovadas, nenhuma por cobrança |

As duas reprovadas são de gravação da mentoria perdida, por dizer mais do que o plano permitia. Em produção, de 35 rascunhos, 2 precisaram de nova tentativa; US$ 0,00058 e 6,4 s por rascunho ([painel de evals](04-painel-de-evals.md), [ADR 0006](adr/0006-planejador-voz-guardrails.md)). Limite: uma rodada de eval por versão, e o juiz ainda não foi calibrado com a Carol.

## 7. O que o contato fez, em casos

Conversas reais no DigiSac ligadas a tickets da fila, de 26/11 a 09/12, descritas sem dado pessoal:

- **Destravou:** aviso preventivo (verde) antes da mentoria revelou que uma aluna tinha sido movida de turma por engano e estava sem acesso. Corrigido no mesmo dia, antes da mentoria.
- **Reativou:** aluno 15 dias parado (amarelo) respondeu ao contato; seis dias depois assistiu às aulas atrasadas e mandou a entrega.
- **Fidelizou:** aluna em momento pessoal difícil (vermelho, falta na mentoria e risco de entrada) aceitou a proposta da líder para seguir no próprio ritmo em vez de sair.

## 8. Riscos e limitações conhecidos

- **Sem grupo de controle** (decisão do Comex de 09/11): toda leitura é antes × depois e contra o histórico.
- **Limite semanal por semana de calendário:** um ticket pode reabrir no dia seguinte quando a semana vira. É um limite conhecido da v1, em `processar_carga`.
- **Carga diária depende de uma tarefa agendada numa conta pessoal do Claude.** Hoje está na conta do Felipe; o João a recria na conta dele antes de 18/12, quando o acesso do Felipe acaba ([runbook](runbook.md)).
- **Desfecho registrado à mão** pode divergir do WhatsApp.
- **Escala pequena:** 61 alunos, cerca de 13% dos 483 alunos ativos nas turmas do Clinic.

## 9. Próximos 90 dias

| Quando | O quê |
|---|---|
| Janeiro | Fila com as turmas de janeiro; ~30 sinais com desfecho para ler a retomada; conta financeira refeita só com churn; ticket azul v1.1 ligado para turmas NCL futuras |
| Fevereiro | Taxa de edição do rascunho; entender o uso de 15% pelo botão |
| Março | Primeira leitura de churn das NCL contra a meta; avaliar o modelo de risco, hoje rodando em paralelo, com os contatos registrados |

## Fontes

Supabase `engajamento-cx` (`tickets`, `v_kpi_prazo`, `rascunhos`, `sinais_diarios`), consultas de 10 e 11/12/2026 · painel "Fila CX e churn" (linha de base de 06/12) · dashboard de cancelamentos (nov/25 a out/26; recorte de 04/12) · [`evals/README.md`](../evals/README.md) · planilha de ROI · DigiSac, conversas de 26/11 a 09/12.
