# 06 · Case · O aluno que ninguém viu parar

**MEVBrasil · CX do MevClinic · Certificação FDE (Delta Academy) · dezembro de 2026**

---

## Contexto

A MEVBrasil é uma escola de Medicina do Estilo de Vida para médicos. O principal produto, o MevClinic, é uma formação de 120 horas com aulas gravadas na LearnWorlds, mentorias ao vivo por turma e entregas práticas. Cada turma tem uma líder de CX (Carol, Jéssica ou Tamires) que acompanha os alunos do acolhimento ao fim da formação.

## O problema

O MevClinic perdia **R$ 185 mil por mês** com cancelamentos. Em 41% a 50% deles o aluno estava parado havia mais de 30 dias, e ninguém tinha falado com ele, ou, se falou, não ficou registrado. Dois em cada três reais perdidos nasciam antes de a turma abrir ou nos primeiros 60 dias.

O shadowing com o CX (15 e 23/10) mostrou por quê. A turma era revisada em bloco, uma vez por semana, na ordem das mentorias da semana seguinte. A líder cruzava quatro lugares (LearnWorlds, Notion, WhatsApp e agenda) e classificava de cabeça. Quem estava atrasado só recebia contato se sobrasse tempo; cada mensagem era escrita do zero; e o contato não ficava em sistema nenhum.

E o tempo pesa: dos alunos que chegam a 14 dias parados, 52% voltam a estudar sozinhos; com 30 dias, só 31%.

**O pedido original** era uma plataforma de back-office completa para o CX. O discovery reduziu para o pedaço que mexe no dinheiro: **descobrir cedo quem parou e garantir que alguém fale com ele**. O resto ficou para uma v2.

## O que construímos

Uma fila diária que mostra a cada líder quais alunos contatar, por quê, até quando e com qual mensagem.

1. **Às 5h41**, uma carga junta LearnWorlds (progresso, acesso e presença nas mentorias, que vem do Meet) e Notion (turmas, mentorias, fichas e formulário de perfil).
2. **Regras em código**, fechadas com a Carol, transformam os sinais em **um ticket por aluno**, com cor, todos os motivos e prazo: vermelho no mesmo dia (risco na entrada, onboarding travado, 30 dias parado), amarelo em 2 dias úteis (14 dias parado, falta na mentoria), verde antes da mentoria (teoria do módulo pendente).
3. **A IA escreve um rascunho** de WhatsApp. Um planejador em código decide o conteúdo, o modelo só escreve e guardrails em código conferem o texto antes de ele chegar à líder.
4. **A líder decide**: revisa, envia pelo próprio WhatsApp e registra o contato e o desfecho.

Duas travas protegem o aluno: um ticket aberto por vez e no máximo um contato por semana.

**Stack:** Supabase (banco, regras e acesso só por funções), n8n (progresso diário e rascunhos), Lovable (tela da fila, login Google por equipe), OpenAI `gpt-6-luna` para o texto. Nenhum dado de aluno sai do ambiente da empresa além do mínimo para escrever a mensagem (primeiro nome em marcador, turma, motivos, próxima mentoria).

## Decisões que valeram

- **Regra decide, IA escreve, pessoa envia.** A detecção não usa IA: é regra sobre dado, com evidência (14 e 30 dias), testável e explicável para o CX. A IA está só onde há julgamento de texto. Ninguém muda cor ou prazo à mão.
- **Tirar a decisão do prompt.** Até a v3.2, cada erro do rascunho virava uma regra nova no prompt; chegou a 33 regras e o eval reprovou 15 de 22 mensagens, 10 delas soando como cobrança. Separar decidir (código) de escrever (modelo) acabou com a cobrança: na rodada como em produção, 2 de 26 reprovadas, nenhuma por cobrança, a US$ 0,00058 e 6,4 segundos por rascunho. As duas que sobraram são de gravação perdida, o próximo ajuste.
- **Machine learning só onde ganha da regra.** A banca do hotseat perguntou se um modelo escolheria melhor quem contatar. O estudo mostrou ganho pequeno sobre uma regra simples (AUC 0,649 na base de teste; 0,57 na coorte nova) e, mais importante, que o modelo prevê quem não volta, não quem volta *porque* foi contatado. O modelo roda em paralelo, sem mudar tickets, até haver contatos suficientes para medir o efeito do contato.
- **Não duplicar o que o CX já faz.** O ticket azul, para alunos que esperam muito pela turma, nasceu com boas-vindas, T−21 e T−7. Ao confrontar com a rotina do CX, os três saíram: o acolhimento já acontece em 24 horas, e T−21 e T−7 já são a régua de comunicação da turma. Ficou só o contato a cada 15 dias úteis para quem espera mais de 45 dias, que ninguém fazia.

## Resultados até 11/12

- **Adoção:** antes, nenhum contato registrado. Agora, as três líderes usam a fila todo dia útil e **88% dos tickets** são contatados no prazo da cor desde 30/11 (meta de 90%; eram 62,5% em 03/12).
- **Retomada:** os alunos parados que receberam contato e já tiveram desfecho voltaram a estudar, mas são poucos casos (faixa de 61% a 100%). É um sinal coerente, não prova. A leitura sai com ~30 casos, no fim de janeiro.
- **Churn:** cedo demais. A meta de −R$ 36 mil por mês amadurece em março de 2027.
- **Na conversa com o aluno:** o contato **destravou** uma aluna movida de turma por engano antes da mentoria, **reativou** um aluno 15 dias parado que mandou a entrega seis dias depois, e **fidelizou** uma aluna em momento pessoal difícil, que aceitou seguir no próprio ritmo em vez de sair.

Números e ressalvas: [relatório de impacto](05-relatorio-de-impacto.md).

## O que não funcionou (ainda)

- **O rascunho é pouco usado pelo botão:** 15% dos rascunhos foram enviados pela fila. As líderes contatam, mas escrevem por fora ou editam muito. Antes de pensar em envio com aprovação, é preciso entender por quê.
- **Sem grupo de controle**, nunca vamos separar com certeza o efeito da fila do efeito de um produto novo (as turmas NCL começaram junto com ela).
- **A carga diária roda numa tarefa agendada na conta de uma pessoa.** Funcionou para construir rápido, mas é um ponto único de falha. O que reduz o risco: o runbook, o bloqueio automático da carga e o plano de levá-la para o n8n lendo o lake.
- **Desfecho registrado à mão** às vezes diverge do WhatsApp.
- **A fila cobre 61 alunos**, cerca de 13% dos ativos. Na escala de hoje, a retomada sozinha não fecha a meta financeira.

## Quem cuida depois de 15/12

| Quem | O quê |
|---|---|
| CX (Carol, Jéssica, Tamires) | Operam a fila todo dia útil. Carol é a dona das regras: cor, prazo e motivos |
| João Azevedo | n8n, Supabase, app no Lovable, rascunho de IA, evals e a tarefa agendada da carga diária; responde quando a carga falha |
| Tiago | Dados: ingestão, lake e modelos do dbt que alimentam a fila; revisa mudanças de dados por PR |

Não há passagem para outro time: a empresa é pequena e não tem equipe de sistemas para receber a fila, então o João segue dono do sistema. O risco de depender de uma pessoa fica coberto pelo [runbook](runbook.md) e pelo bloqueio automático da carga, que mantém a fila do dia anterior em vez de abrir ticket errado.

## Próximos 90 dias

- **Janeiro:** fila com as turmas de janeiro, ticket azul ligado para as turmas NCL futuras, leitura da retomada com ~30 casos.
- **Fevereiro:** taxa de edição do rascunho e por que ele é pouco usado.
- **Março:** primeira leitura de churn das NCL contra a meta; avaliar o modelo de risco com os contatos registrados.

## O que fica para outros times

Os dados que a fila organizou (contatos com data, autora e desfecho; sinais diários por aluno; presença por mentoria) não existiam antes e servem para outros projetos do CX e dos dados, a começar pelo modelo de efeito do contato.

---

## Assinaturas

A Carol assina como dona do processo no CX, validando o que este case diz da rotina das líderes e dos resultados.

Esta cópia traz os reais multiplicados por um fator de confidencialidade, os mesmos do deck da banca. A versão assinada, com os valores reais, fica na MEVBrasil. Percentuais e contagens não mudam.

| Nome | Papel | Assinatura | Data |
|---|---|---|---|
| Carol | Dona do processo (CX) |  |  |
| João Azevedo | FDE |  |  |
