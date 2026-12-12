// Regras de negócio da mensagem: O QUE a líder pede, em que ordem, o que pode ser citado e com que prazo.
//
// Mudou a regra de negócio? Edite AQUI (e o teste em teste-planejador.js), não o prompt.
// O prompt (evals/prompt_voz_vN.md, versão em rascunho.js) só diz COMO escrever: tom, voz da líder, forma.
// Lido pelo planejador (planejador.js) e pelos guardrails (guardrails.js).
const REGRAS = {
  VERSAO: "regras_v1",

  // "em breve" = até N dias. Usada no aviso preventivo e no Encontro de Abertura com onboarding pendente.
  DIAS_EM_BREVE: 3,

  // Aula de teoria concluída = status 'completed' OU percentual >= este valor (o app do celular nem sempre marca
  // a conclusão). Mesmo critério do ticket verde no SQL (ticket_verde_v1). Gravação continua só com 'completed'.
  TEORIA_CONCLUIDA_PCT: 90,

  // Teoria do módulo = só aula de vídeo que não é gravação (PDF, e-book, live e questionário não contam).
  // Mesmo filtro do ticket verde no SQL (ticket_verde_v1_2): a mensagem não cobra o que o ticket não cobra.
  TEORIA_UNIDADE_TIPO: "video",

  // Ordem de prioridade quando o aluno tem vários motivos: o primeiro que se aplica vira o pedido principal.
  //   onboarding: onboarding não concluído (sem ele o aluno não acessa o conteúdo)
  //   acolher:    parado há 30 dias ou mais, ou faltas acumuladas sem nada concluído
  //   preventivo: mentoria em até DIAS_EM_BREVE dias com o módulo dela pendente
  //   gravacao:   faltou a mentoria e a gravação não aparece assistida
  //   retomar:    parado há 14 dias ou mais
  //   espera:     turma ainda não começou, onboarding concluído
  PRIORIDADE: ["onboarding", "acolher", "preventivo", "gravacao", "retomar", "espera"],

  // Faltas para considerar "faltas acumuladas" (com nada concluído na plataforma).
  FALTAS_ACUMULADAS: 2,

  // Prazo da pergunta final. null = pergunta sem prazo.
  PRAZO: {
    padrao: "ainda esta semana",
    preventivo: "antes da mentoria",
    onboarding_encontro: "antes do encontro",
    espera: null,
  },

  LINK: "https://aulas.mevbrasil.com.br/",

  // Tema de cada módulo: usado para ligar o formulário de perfil ao pedido.
  TEMA_MODULO: { 0: "o começo da formação", 1: "precificar a consulta", 2: "avaliar", 3: "prescrever", 4: "acompanhar" },

  // Campos do formulário de perfil que podem ir ao modelo, na ordem de preferência.
  // Objetivo de negócio (faturamento) NUNCA vai.
  PERFIL_CAMPOS: [
    ["principal_barreira", "principal barreira"],
    ["apoio_desejado", "apoio desejado"],
    ["objetivo_clinico", "objetivo clínico"],
    ["barreiras", "barreiras"],
    ["razao_entrar", "razão de entrar"],
  ],

  // Em que pedidos o formulário pode ser usado (onboarding e acolhimento: não).
  PERSONALIZA: { preventivo: true, gravacao: true, retomar: true, espera: true, onboarding: false, acolher: false },

  // Tentativas de geração antes de virar 'reprovado' (a 2ª e a 3ª recebem o que falhou).
  TENTATIVAS: 3,
};
