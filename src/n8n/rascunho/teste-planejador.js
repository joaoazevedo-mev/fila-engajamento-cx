// Teste do planejador e dos guardrails, sem rede e sem modelo:
//   python3 src/n8n/rascunho/roda-teste.py
// CASOS_V4 (evals/casos_v4.json) e as funções da biblioteca são injetados pelo roda-teste.py.

let ok2 = 0, falhou2 = 0;
function teste2(nome, fn) {
  try { fn(); ok2++; console.log("  ✓ " + nome); }
  catch (e) { falhou2++; console.log("  ✗ " + nome + "\n      " + e.message); }
}
function igual2(a, b, oque) {
  const x = JSON.stringify(a), y = JSON.stringify(b);
  if (x !== y) throw new Error(`${oque || ""}\n      obtido:   ${x}\n      esperado: ${y}`);
}
const regras = (ps) => ps.map((p) => p.regra);

console.log("planejador: casos do eval (plano esperado)");
for (const c of CASOS_V4.casos) {
  teste2(c.codigo, () => {
    const p = planejar(c.fatos);
    const e = c.plano_esperado;
    igual2([p.tipo, !!p.complemento, p.pode_citar.datas], [e.tipo, e.complemento, e.datas], c.codigo);
  });
}

console.log("planejador: regras");
const F = (x) => Object.assign({ turma: "NCL99", hoje: "2026-12-03", inicio_turma: null, motivos: [], ultima_atividade: null,
  onboarding_concluido: true, mentorias: [], gravacoes: {}, modulos: {}, proxima_mentoria: null, perfil: null }, x);
teste2("onboarding: Abertura em 3 dias cita a data; em 4 dias não", () => {
  const em3 = planejar(F({ onboarding_concluido: false, inicio_turma: "2026-12-06" }));
  igual2([em3.pode_citar.datas, em3.prazo], [["06/12"], "antes do encontro"]);
  const em4 = planejar(F({ onboarding_concluido: false, inicio_turma: "2026-12-07" }));
  igual2([em4.pode_citar.datas, em4.pode_citar.mentorias, em4.prazo], [[], [], "ainda esta semana"]);
});
teste2("onboarding: não personaliza nem cita a próxima mentoria", () => {
  const p = planejar(F({ onboarding_concluido: false, perfil: { principal_barreira: "tempo" },
    proxima_mentoria: { data: "2026-12-04", modulo: 1, tema: "Como precificar" } }));
  igual2([p.tipo, p.perfil, p.pode_citar.mentorias], ["onboarding", null, []]);
});
teste2("falta não confirmada vira contexto e marca o plano", () => {
  const p = planejar(F({ motivos: ["falta_mentoria"], mentorias: [{ data: "2026-12-01", modulo: 2, tema: "Como avaliar", situacao: "falta_nao_confirmada" }],
    gravacoes: { 2: "sem_visualizacao" }, modulos: { 2: "completo" } }));
  igual2([p.tipo, p.falta_nao_confirmada], ["gravacao", true]);
});
teste2("gravação já assistida não vira pedido", () => {
  const p = planejar(F({ motivos: ["falta_mentoria"], mentorias: [{ data: "2026-12-01", modulo: 2, tema: "Como avaliar", situacao: "faltou" }],
    gravacoes: { 2: "assistida" }, modulos: { 2: "metade" } }));
  igual2([p.tipo, p.pedido.o_que], ["retomar", "avançar nas aulas do Módulo 2 (avaliar), que está com cerca de metade das aulas concluídas"]);
});
teste2("parado há 30 dias acolhe antes do preventivo", () => {
  const p = planejar(F({ motivos: ["inativo_30d"], modulos: { 1: "metade" }, proxima_mentoria: { data: "2026-12-05", modulo: 1, tema: "Como precificar" } }));
  igual2([p.tipo, p.tom, p.perfil], ["acolher", "acolher", null]);
});
teste2("ticket verde: preventivo mesmo com a mentoria a mais de 3 dias corridos (fim de semana no meio)", () => {
  const p = planejar(F({ hoje: "2026-12-10", motivos: ["conteudo_pendente"], modulos: { 1: "metade" },
    proxima_mentoria: { data: "2026-12-15", modulo: 1, tema: "Como precificar" } }));
  igual2([p.tipo, p.prazo], ["preventivo", "antes da mentoria"]);
});
teste2("sem conteudo_pendente, 5 dias corridos não é preventivo", () => {
  const p = planejar(F({ hoje: "2026-12-10", motivos: [], modulos: { 1: "metade" },
    proxima_mentoria: { data: "2026-12-15", modulo: 1, tema: "Como precificar" } }));
  igual2(p.tipo === "preventivo", false);
});
teste2("fatosDeTabelas: teoria com percentual >= 90 conta como concluída", () => {
  const f = fatosDeTabelas({
    hoje: "2026-12-10", ticket: { cohort: "NCL99", motivos: ["conteudo_pendente"] },
    sinais: { onboarding_stage: "fim", proxima_mentoria_date: "2026-12-15", proxima_mentoria_modulo: 1 },
    turma: { inicio_date: "2026-10-01" }, perfil: null, mentorias: [],
    progresso: [{ unidade_id: "a", modulo_n: 1, unidade_tipo: "video", eh_gravacao: false, status: "x", percentual: 95 },
      { unidade_id: "b", modulo_n: 1, unidade_tipo: "video", eh_gravacao: false, status: "completed", percentual: 40 }],
  });
  igual2(f.modulos, { 1: "completo" });
});
teste2("fatosDeTabelas: teoria conta só vídeo (PDF, e-book e live pendentes não pesam)", () => {
  const f = fatosDeTabelas({
    hoje: "2026-12-10", ticket: { cohort: "NCL99", motivos: ["conteudo_pendente"] },
    sinais: { onboarding_stage: "fim", proxima_mentoria_date: "2026-12-15", proxima_mentoria_modulo: 2 },
    turma: { inicio_date: "2026-10-01" }, perfil: null, mentorias: [],
    progresso: [{ unidade_id: "v1", modulo_n: 2, unidade_tipo: "video", eh_gravacao: false, status: "completed" },
      { unidade_id: "p1", modulo_n: 2, unidade_tipo: "pdf", eh_gravacao: false, status: "x", percentual: 0 },
      { unidade_id: "e1", modulo_n: 2, unidade_tipo: "pbEbook", eh_gravacao: false, status: "x", percentual: 0 },
      { unidade_id: "m1", modulo_n: 2, unidade_tipo: "googleMeet", eh_gravacao: false, status: "x" }],
  });
  igual2(f.modulos, { 2: "completo" });
});
teste2("sem motivo que se aplique: conversa sem link", () => {
  const p = planejar(F({}));
  igual2([p.tipo, p.link], ["conversa", null]);
});
teste2("fatosDeTabelas: presença, falta não confirmada, gravação e faixa", () => {
  const f = fatosDeTabelas({
    hoje: "2026-12-03",
    ticket: { cohort: "NCL99", motivos: ["falta_mentoria"] },
    sinais: { onboarding_stage: "fim", last_active_date: "2026-11-30", proxima_mentoria_date: "2026-12-10", proxima_mentoria_modulo: 3, proxima_mentoria_tema: "Como prescrever" },
    turma: { inicio_date: "2026-10-01" },
    perfil: { respondido_em: "2026-10-02", principal_barreira: "tempo", barreiras: '["a","b"]', objetivo_negocio_12m: "R$ 50 mil" },
    mentorias: [{ modulo_n: 1, mentoria_data: "2026-11-10", tema: "Como precificar", presente: true },
      { modulo_n: 2, mentoria_data: "2026-11-24", tema: "Como avaliar", presente: false, confirmado: false },
      { modulo_n: 2, mentoria_data: "2026-11-24", tema: "Como avaliar", presente: false, confirmado: false }],
    progresso: [{ unidade_id: "a", modulo_n: 2, unidade_tipo: "video", eh_gravacao: false, status: "completed" }, { unidade_id: "b", modulo_n: 2, unidade_tipo: "video", eh_gravacao: false, status: "x" },
      { unidade_id: "g2", modulo_n: 2, unidade_tipo: "video", eh_gravacao: true, status: "x" }],
  });
  igual2(f.mentorias.map((m) => m.situacao), ["presente", "falta_nao_confirmada"]);
  igual2([f.gravacoes, f.modulos, f.proxima_mentoria.modulo, f.onboarding_concluido], [{ 2: "sem_visualizacao" }, { 2: "metade" }, 3, true]);
  igual2(f.perfil, { principal_barreira: "tempo", barreiras: "a, b" });
});

console.log("guardrails");
const PL = { turma: "NCL67", link: "https://aulas.mevbrasil.com.br/", pode_citar: { mentorias: ["a mentoria Como prescrever"], datas: ["17/11"] }, falta_nao_confirmada: false };
const BOM = "Oi, [Nome], sou a [Líder], líder da turma NCL67. A gravação da mentoria Como prescrever (17/11) está na plataforma: https://aulas.mevbrasil.com.br/. Se já assistiu, me avisa. Consegue assistir ainda esta semana?";
teste2("texto bom passa", () => igual2(guardrails(BOM, PL), []));
teste2("data fora do plano e data repetida", () => {
  igual2(regras(guardrails(BOM.replace("(17/11)", "(17/11), antes de 03/12,"), PL)), ["data_fora_do_plano"]);
  igual2(regras(guardrails(BOM.replace("(17/11)", "(17/11 e 17/11)"), PL)), ["data_repetida"]);
});
teste2("mentoria fora do plano e 'mentoria Abertura'", () => {
  igual2(regras(guardrails(BOM.replace("Se já", "Na mentoria Como acompanhar a gente segue. Se já"), PL)), ["mentoria_fora_do_plano"]);
  igual2(regras(guardrails(BOM.replace("Se já", "Lembra da mentoria Abertura. Se já"), PL)), ["mentoria_abertura"]);
});
teste2("módulos 8 e 9: títulos reconhecidos (tema_mentoria_v1)", () => {
  const PL8 = Object.assign({}, PL, { pode_citar: { mentorias: ["a mentoria Como se conectar"], datas: ["17/11"] } });
  const B8 = BOM.replace("Como prescrever", "Como se conectar");
  igual2(guardrails(B8, PL8), []);
  igual2(regras(guardrails(B8.replace("da mentoria Como se conectar", "de Como se conectar"), PL8)), ["titulo_solto"]);
  igual2(regras(guardrails(B8.replace("Se já", "Na mentoria Como desenvolver o raciocínio a gente segue. Se já"), PL8)), ["mentoria_fora_do_plano"]);
});
teste2("líder da turma, link, pergunta final", () => {
  igual2(regras(guardrails(BOM.replace("líder da turma NCL67", "da turma NCL67"), PL)), ["lider_da_turma"]);
  igual2(regras(guardrails(BOM.replace("https://aulas.mevbrasil.com.br/", "a plataforma"), PL)), ["link_faltando"]);
  igual2(regras(guardrails(BOM.replace("semana?", "semana."), PL)), ["pergunta_final"]);
  igual2(guardrails(BOM + " 😊", PL), []);
});
teste2("as checagens de produção continuam valendo", () => {
  igual2(regras(guardrails(BOM.replace("Se já assistiu, me avisa.", "Posso te enviar o link da gravação."), PL)), ["promete_enviar"]);
  igual2(regras(guardrails(BOM.replace("Se já assistiu, me avisa.", "Vi que você não assistiu."), PL)), ["afirma_nao_assistiu"]);
  igual2(regras(guardrails(BOM.replace("Se já assistiu, me avisa.", "Podemos fazer uma ligação."), PL)), ["chamada"]);
  igual2(regras(guardrails(BOM.replace("Se já assistiu, me avisa.", "Vi que está atrasado no módulo."), PL)), ["termo_interno", "genero"]);
  igual2(regras(guardrails(BOM.replace("da mentoria Como prescrever", "de Como prescrever"), PL)), ["titulo_solto"]);
  igual2(regras(guardrails(BOM.replace("Oi, [Nome]", "Olá, [Nome]"), PL)), ["abertura"]);
  igual2(regras(guardrails(BOM.replace("Se já assistiu, me avisa.", "Você já fez 3 aulas."), PL)), ["numeros"]);
});
teste2("falta não confirmada só bloqueia quando o plano diz", () => {
  const t = BOM.replace("A gravação", "Senti sua falta na mentoria. A gravação");
  igual2(guardrails(t, PL), []);
  igual2(regras(guardrails(t, Object.assign({}, PL, { falta_nao_confirmada: true }))), ["falta_nao_confirmada"]);
});
teste2("ressalvas não bloqueiam", () => {
  const p = guardrails(BOM.replace("Consegue", "Fico animada! 😊 Consegue") + " 🙌", PL);
  igual2([regras(p), bloqueios(p).length], [["emojis", "genero"], 0]);
});

console.log("provedores");
teste2("corpo e leitura OpenAI e Anthropic", () => {
  const m1 = { id: "gpt-6-luna", esforco: "high", max_tokens: 8000, preco: { entrada: 0.1, saida: 0.5 } };
  const c1 = corpoProvedor(m1, { sistema: "S", entrada: "E" });
  igual2([c1.model, c1.reasoning_effort, c1.messages.length], ["gpt-6-luna", "high", 2]);
  const r1 = leProvedor(m1, { statusCode: 200, headers: { "openai-processing-ms": "10" }, body: { choices: [{ message: { content: " Oi " }, finish_reason: "stop" }], usage: { prompt_tokens: 1000, completion_tokens: 1000 } } });
  igual2([r1.texto, r1.latencia_ms, Math.round(r1.custo_usd * 1e6)], ["Oi", 10, 600]);
  const m2 = { id: "claude-haiku-5-5", max_tokens: 2000, preco: { entrada: 0.1, saida: 0.5 } };
  const c2 = corpoProvedor(m2, { sistema: "S", entrada: "E" });
  igual2([c2.system, c2.messages], ["S", [{ role: "user", content: "E" }]]);
  igual2(leProvedor(m2, { statusCode: 200, body: { content: [{ type: "text", text: "Oi" }], stop_reason: "end_turn", usage: { input_tokens: 1, output_tokens: 1 } } }).texto, "Oi");
  igual2(leProvedor(m2, { statusCode: 529, body: { error: { message: "Overloaded" } } }).erro, "anthropic HTTP 529: Overloaded");
});

console.log(`\n${ok2} passaram · ${falhou2} falharam`);
