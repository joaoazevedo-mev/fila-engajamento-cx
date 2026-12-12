# 02 · Contrato de sucesso

O que a MEVBrasil espera da fila de engajamento do CX, como isso vai ser medido e o que faz o projeto continuar, mudar ou parar. Vale para a v1 em produção desde 26/11/2026 nas turmas NCL do MevClinic.

| | |
|---|---|
| Patrocinador | Caio (CEO) |
| Dona do processo | Carol (CX) |
| Validação dos números financeiros | Renata (financeiro) |
| Construção | João Azevedo (FDE) · Felipe Moreira (FDE) |
| Data | 11/12/2026 |
| Primeira revisão | Fim de janeiro de 2027, quando houver ~30 sinais com desfecho |
| Revisão do resultado financeiro | Fim de março de 2027 (1º trimestre fechado) |

---

## 1. O problema que o contrato cobre

O MevClinic perde **R$ 185 mil por mês** com cancelamentos (5,3 por mês, nov/25 a out/26). Em 41% a 50% deles o aluno estava parado havia mais de 30 dias sem contato registrado, e 2 em cada 3 reais perdidos nascem antes da abertura da turma ou nos primeiros 60 dias. O contato do CX seguia o calendário das mentorias, não o comportamento do aluno. Detalhes e fontes: [README, seção 2](../README.md#2-dor-e-problema).

## 2. A aposta

Se a líder falar com o aluno **quando o sinal aparece** (14 dias parado, falta na mentoria, onboarding travado, risco na entrada), mais alunos voltam a estudar, e quem volta a estudar cancela menos. A fila faz a primeira parte acontecer todo dia; a segunda é o que este contrato mede.

## 3. Indicadores

| Tipo | Indicador | Como se mede | Linha de base | Meta | Quando |
|---|---|---|---|---|---|
| **Resultado** | Retomada após o sinal | Entre os alunos que chegam a 14 dias sem estudar e recebem contato, quantos têm pelo menos um dia de estudo nos 14 dias seguintes | 52% (coorte histórica de 495 alunos; 55,6% nas turmas CLI46 a CLI66) | **60%** | 1ª leitura no fim de jan/27 |
| **Resultado** | Perda líquida mensal com cancelamentos no MevClinic | Contrato a arrecadar menos multa, só pedidos que terminaram em churn, pelo mês do pedido (dashboard de cancelamentos) | R$ 185 mil/mês | **−R$ 36 mil/mês** no 1º tri/2027 | Amadurece ~108 dias após entrar no ar |
| **Adoção** | Tickets contatados no prazo da cor | Data do contato registrado até o prazo, sobre os tickets com prazo vencido ou contato feito | Não medido (não havia registro) | **90%** | Semanal |
| **Qualidade** | Mensagens do eval reprovadas pelo juiz | Rodada do eval a cada versão do prompt ([`evals/`](../evals/)) | Não havia IA antes do projeto | **0** (passa a valer de fato quando o juiz for calibrado com a Carol) | A cada versão |
| **Operação** | Custo e tempo por rascunho | Tabela `rascunhos` | Escrita manual | Acompanhar; sem meta | Mensal |
| **Proteção** | Alunos com mais de um ticket aberto | Consulta em `tickets` | — | **0** | Diário |
| **Proteção** | Horas semanais do CX em engajamento | Autodeclarado + shadowing | ~4 h/semana | **Manter em até ~4 h/semana** | Na revisão de jan/27 |

**Por que esta meta de perda.** −R$ 36 mil/mês é cerca de 20% da perda mensal. Exige em torno de 8 retomadas a mais por mês que de outra forma virariam cancelamento. Na escala de hoje (61 alunos), a fila sozinha não chega lá: depende de crescer com as turmas de janeiro e de os sinais de entrada e de onboarding funcionarem. A conta está no [relatório de impacto](05-relatorio-de-impacto.md).

## 4. Como os números serão lidos

- **Não há grupo de controle** (decisão do Comex de 09/11/2026). A leitura é antes × depois e contra o histórico das turmas CLI, com a mesma régua nos dois lados.
- **Viés conhecido:** as turmas NCL são um produto novo e a fila começou junto com elas. Uma diferença NCL × CLI mistura produto, época e fila. Por isso o contrato não atribui à fila a queda de churn sozinha; a retomada é o indicador que mais se aproxima do efeito do contato.
- **Amostra:** com menos de ~30 sinais com desfecho, a faixa de confiança é larga demais para concluir. Com o recesso (22/12 a 04/01), isso deve acontecer no fim de janeiro.
- **Recorte financeiro:** o valor em reais só cobre churn (Customer Churn e Churn Produto). Reembolso em 7 dias e abandono ficam de fora da conta, para não misturar bases.
- Cancelamentos por motivo financeiro ou de saúde (~43% dos motivos) estão fora do alcance da fila e não serão cobrados dela.

## 5. O que cada lado se compromete a fazer

**CX (Carol, Jéssica, Tamires)**

- Abrir a fila todo dia útil, junto com os acolhimentos.
- Registrar todo contato e todo desfecho na fila, mesmo quando a conversa começou fora dela.
- Avisar quando um sinal estiver errado (fechar como `ticket_indevido`) em vez de ignorar o ticket.
- Carol: decidir mudanças de regra (cor, prazo, motivos) e calibrar o juiz do eval.

**Projeto (João, com apoio do Tiago nos dados)**

- Manter a carga diária, a fila e os rascunhos funcionando; responder no mesmo dia quando a carga falhar.
- Não mudar regra sem a Carol.
- Publicar os indicadores da seção 3 nas datas combinadas.

## 6. O que faz continuar, mudar ou parar

| Na revisão de janeiro | Decisão |
|---|---|
| Adoção ≥ 90% e retomada com faixa acima de 52% | Continua e escala para as turmas NCL de janeiro e as turmas futuras |
| Adoção ≥ 90% e retomada sem diferença do histórico | Revisar a régua com a Carol (sinal, prazo, mensagem) antes de escalar |
| Adoção < 80% por 3 semanas seguidas | Entender o motivo com as líderes antes de qualquer outra mudança: a fila não está sendo usada |
| Horas do CX em engajamento acima de ~4 h/semana | Reduzir sinais ou volume antes de escalar |
| Qualquer aluno com dois tickets abertos ou contato acima do limite semanal | Corrigir antes de qualquer outra entrega |

No fim de março, o resultado financeiro do 1º trimestre decide se a meta de −R$ 36 mil/mês se mantém, sobe ou é revista com o financeiro.

## 7. O que fica fora do contrato

- Envio automático de mensagens: a líder sempre decide e envia.
- API oficial do WhatsApp.
- Turmas legadas (CLI) e o back-office completo do CX.
- Inadimplência: tratada em outro projeto.

## 8. Assinaturas

Esta cópia traz os reais multiplicados por um fator de confidencialidade, os mesmos do deck da banca. A versão assinada, com os valores reais, fica na MEVBrasil. Percentuais e contagens não mudam.

| Nome | Papel | Assinatura | Data |
|---|---|---|---|
| Caio | Patrocinador (CEO) |  |  |
| Carol | Dona do processo (CX) |  |  |
| Renata | Financeiro: valida linha de base e meta em reais |  |  |
| João Azevedo | FDE |  |  |
