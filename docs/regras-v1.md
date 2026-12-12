# Regras da fila · versão 1

Definidas pelo projeto a partir dos dados e fechadas com a Carol (dona do processo no CX) em 16/11/2026. Revisar depois das primeiras semanas de uso.

> **Mudou em 26/11/2026:** a dona do ticket é sempre a líder da turma no Notion. Não haverá tabela de cobertura: quem cobre férias troca o filtro de líder na fila. Ver [controle de acesso](../.specs/features/controle-de-acesso/spec.md).

## Cores, sinais e prazos

| Cor | Prazo do primeiro contato | Sinais | Fonte |
|---|---|---|---|
| **Vermelho** | Mesmo dia útil | Risco de entrada: pagamento prorrogado, espera longa até a 1ª aula (a partir de 60 dias) ou pendência na venda | Notion (fichas e turmas) |
| | | Onboarding não concluído 7 dias após o acolhimento, ou falta na reunião de onboarding | LearnWorlds (gold) |
| | | 30 dias sem atividade real | LearnWorlds (gold) |
| | | Dois ou mais sinais amarelos ao mesmo tempo | combinação |
| **Amarelo** | Até 2 dias úteis | 14 dias sem atividade real (login não conta) | LearnWorlds (gold) |
| | | Falta na mentoria: ticket no dia seguinte | Presença (LearnWorlds + n8n) |
| | | Entrega não feita: ticket no dia seguinte ao prazo | a mapear |
| **Verde** | 1 dia útil antes da mentoria | Mentoria em até 3 dias úteis com teoria do módulo pendente (desde 04/12/2026, atrás da chave `ticket_verde_ativo`) | LearnWorlds (progresso por aula) + Notion (Mentorias) |

- **Vários sinais:** um ticket só, com a **cor mais alta** e todos os motivos.
- **Aviso preventivo (verde):** é o único sinal verde. Abre **3 dias úteis antes** da mentoria do módulo N (N ≥ 1) se algum vídeo de teoria do módulo estiver pendente, e vence **1 dia útil antes** da mentoria. Teoria = só vídeo (desde 06/12: PDF, e-book, gravação e live não contam). Vídeo concluído = `completed` ou percentual ≥ 90.
- **Recesso:** o verde não abre se houver recesso entre o dia e a mentoria. Para uma mentoria logo depois do recesso, ele só abre nos dias úteis da janela depois do fim do recesso.
- **Cascata:** o verde só abre se o aluno não tiver nenhum sinal vermelho ou amarelo. Se um aparecer com o verde aberto, o ticket escala de cor.
- **Fim do verde:** se a janela passa sem contato, o ticket fecha sozinho como `preventivo_expirou`. Se o aluno conclui a teoria antes, fecha como `voltou_sem_contato`. Sem a foto do progresso do dia, o verde não é calculado (sai um alerta).
- **Por que 14 e 30 dias:** dos alunos que chegam a 14 dias parados, 52% voltam a estudar; com 30 dias, só 31% (coorte de 495 alunos). Por isso 30 dias já é vermelho.
- **Onde a regra vive:** hoje, a cor, os motivos e o prazo são calculados no Supabase, em funções SQL (`cx_v1.build_fila_diaria` e `public.processar_carga`), sobre a carga diária; a fila só mostra. O destino é uma tabela de sinais no gold do dbt, revisada por PR no repositório de dados ([ontologia, seção 3](01-ontologia.md#3-caminho-do-dado-até-a-fila)).

**Fica fora da fila:** o lembrete comum de entrega (uma semana antes e no dia) continua na régua de mensagens para todos. A fila é só para quem claramente vai ter ou já teve problema.

## Quem cuida

- **Dona do ticket:** a líder da turma do aluno. O aluno já tem a líder como referência; outra pessoa falando com ele faz perder essa referência.
- **Aluno mudou de turma:** o ticket vai para a líder da nova turma.
- **Todos veem todos os tickets.** A fila abre filtrada nos tickets de cada líder, e o filtro pode ser trocado.
- **Férias ou folga programada:** antes da ausência, define-se quais turmas cada colega assume. Ninguém pega todas as turmas de quem saiu. Na v1, a colega filtra as turmas que está cobrindo. Depois, uma tabela de cobertura no Supabase (turma, líder substituta, início, fim) passa os tickets para ela automaticamente.
- **Falta não programada:** os vermelhos do dia são redistribuídos no dia a dia.

## Prazo

- **O prazo conta até o contato feito**, não até a resposta do aluno.
- A fila atualiza **uma vez por dia**, de madrugada. Olhar a fila é uma das primeiras tarefas do dia, junto com os acolhimentos.

## Travas

- **Um ticket por aluno de cada vez.** Quem bate em vários sinais tem um ticket só, com todos os motivos.
- **No máximo um contato por semana** por aluno.
- **Recesso de fim de ano:** a fila fica desligada. A contagem recomeça no período seguinte.

## Quando o ticket fecha

1. A analista faz o contato e registra: o ticket sai do prazo e fica com uma tarefa de acompanhamento.
2. No acompanhamento, ela confere se o aluno respondeu ou voltou a estudar. Se não, manda no máximo mais uma mensagem e fecha.
3. Se o aluno continuar parado, o sinal volta a abrir um ticket no ciclo seguinte, respeitando o limite semanal.

## Mensagem

Até a fase 4 (dezembro), a fila abre o WhatsApp do aluno e a líder escreve a mensagem. Depois, o rascunho vem pronto, com IA, para ela revisar.

## Comportamentos assumidos na v1

- **Tom do aviso preventivo:** contatos 2 a 3 dias antes da mentoria já geraram respostas defensivas ("ainda tenho tempo"). Por isso o rascunho do verde oferece ajuda e não cobra; o planejador manda isso ao modelo.
- **Verde e limite semanal:** um verde contatado conta no limite de um contato por semana e pode segurar um amarelo ou vermelho que surja depois na mesma semana. Aceito na v1, porque o aluno já foi contatado naquela semana.
- **Extensão de prazo:** não há registro de quem está em extensão. Se abrir ticket para um aluno em extensão, a líder fecha com `fora_do_escopo`.
- **Recesso:** de 22/12/2026 a 04/01/2027, cadastrado em `feriados`. A carga roda, mas nenhum ticket abre; a fila volta em 05/01/2027.

## Para versões futuras

- Verde de entrega (entrega em 3 dias com conteúdo pendente) e amarelo de entrega não feita: dependem de uma fonte confiável para o prazo e a entrega feita (atividade na LearnWorlds, formulário ou planilha).
- Ler respostas e cliques nas mensagens, para saber se o contato funcionou.
- Registrar preferências do aluno (por exemplo, quem não quer contato antes da mentoria).
- Testar outra pessoa contatando quando o aluno não responde à líder.
