// Teste do progresso-lw.js, sem rede e sem credencial:
//   python3 n8n/progresso-lw/roda-teste.py   (sem Node, usa o JavaScriptCore do macOS)
//   node n8n/progresso-lw/teste-progresso-lw.js
// Dados fictícios: ids inventados, nenhum aluno real.

const L = require("./progresso-lw.js");

let ok = 0, falhou = 0;
function teste(nome, fn) {
  try { fn(); ok++; console.log("  ✓ " + nome); }
  catch (e) { falhou++; console.log("  ✗ " + nome + "\n      " + e.message); }
}
function igual(a, b, oque) {
  const x = JSON.stringify(a), y = JSON.stringify(b);
  if (x !== y) throw new Error(`${oque || ""}\n      obtido:   ${x}\n      esperado: ${y}`);
}
function verdade(c, oque) { if (!c) throw new Error(oque || "esperava verdadeiro"); }

const pg = (data, meta) => ({ statusCode: 200, body: { data, meta: meta || { page: 1, totalPages: 1 } } });
const grupo = (title, courses, tags) => ({ title, tags: tags || ["mevclinic"], products: { courses } });

console.log("moduloDe / ehGravacao");
teste("Módulo N, Passo N e Abertura", () => {
  igual(L.moduloDe("Módulo 3 - Como PRESCREVER em uma consulta de MEV? "), 3);
  igual(L.moduloDe("Modulo 10 - Introduzindo TÉCNICAS"), 10);
  igual(L.moduloDe("Passo 0 - Introdução à Trilha Fundamental (Abertura)"), 0);
  igual(L.moduloDe("Introdução à Trilha Fundamental (Abertura)"), 0);
  igual(L.moduloDe("ENTREGA I - PRECIFICAÇÃO DA CONSULTA (Mês 1)"), null);
  igual(L.moduloDe("Aprofundamento - CARPA"), null);
});
teste("gravação é vídeo com título começando por Gravação", () => {
  verdade(L.ehGravacao("Gravação Mentoria - Avaliar", "video"));
  verdade(L.ehGravacao("Gravação - Encontro de Abertura", "ivideo"));
  verdade(L.ehGravacao("gravacao mentoria - prescrever", "video"));
  verdade(!L.ehGravacao("Mentoria Avaliar", "googleMeet"), "Meet não é gravação");
  verdade(!L.ehGravacao("Encontro de Abertura", "video"), "sem o prefixo não conta");
  verdade(!L.ehGravacao("Aula 1 - Gravações e anotações", "video"), "só no começo do título");
  verdade(!L.ehGravacao("Gravação Mentoria - Avaliar", "pdf"), "pdf não conta");
});

console.log("fase0Modo");
teste("data da foto no fuso de São Paulo", () => {
  igual(L.fase0Modo({ agora: new Date("2026-12-01T02:30:00Z"), escrever: true }),
    [{ escrever: true, data_foto: "2026-11-30" }]);
});

console.log("fase1Cursos");
const grupos = [pg([
  grupo("NCL 69", ["mentorias-trilha-fundamental-mevclinic-40-turma-69", "planos-de-acompanhamento", "trilha-fundamental-mevclinic4", "pilares-mev"]),
  grupo("NCL71", ["planos-de-acompanhamento", "trilha-fundamental-mevclinic4"]),
  grupo("NCL 27-01-26", ["trilha-fundamental-mevclinic4"]),
  grupo("CLI 66", ["mentorias-carpa-turma-66"], []),
]), pg([
  grupo("NCL68", ["trilha-fundamental-ncl68"]),
  grupo("NCL 67", ["trilha-fundamental-ncl67"]),
  grupo("BUS6", ["mentorias-mevbusiness-turma-6"], ["BUSINESS"]),
])];
teste("um item por turma com curso próprio, nos dois formatos", () => {
  const r = L.fase1Cursos({ paginasGrupos: grupos });
  igual(r.itens, [
    { turma: "NCL67", curso_id: "trilha-fundamental-ncl67", formato: "trilha_turma", curso_teoria: null },
    { turma: "NCL68", curso_id: "trilha-fundamental-ncl68", formato: "trilha_turma", curso_teoria: null },
    { turma: "NCL69", curso_id: "mentorias-trilha-fundamental-mevclinic-40-turma-69", formato: "mentorias", curso_teoria: "trilha-fundamental-mevclinic4" },
  ]);
  igual(r.erros, []);
  igual(r.avisos, []);
});
teste("página com erro vira erro, sem derrubar as outras", () => {
  const r = L.fase1Cursos({ paginasGrupos: [{ statusCode: 429, body: {} }, grupos[1]] });
  igual(r.itens.map((x) => x.turma), ["NCL67", "NCL68"]);
  igual(r.erros, ["LW: grupos de usuários HTTP 429"]);
});
teste("nenhuma turma encontrada é erro", () => {
  igual(L.fase1Cursos({ paginasGrupos: [pg([grupo("NCL70", ["trilha-fundamental-mevclinic4"])])] }).erros,
    ["nenhuma turma com curso próprio encontrada nos grupos da LW"]);
});
teste("grupo repetido vira aviso", () => {
  const r = L.fase1Cursos({ paginasGrupos: [pg([grupo("NCL 67", ["trilha-fundamental-ncl67"]), grupo("NCL67", ["trilha-fundamental-ncl67"])])] });
  igual(r.itens.length, 1);
  igual(r.avisos, ["NCL67: dois grupos com o mesmo número; usei o primeiro"]);
});

console.log("fase2Pares");
const cursos = L.fase1Cursos({ paginasGrupos: grupos }).itens;
const mat = (curso_id, users, status) => Object.assign({ curso_id }, status ? { statusCode: status, body: {} } : pg(users));
teste("alunos viram pares; formato novo ganha o curso de teoria", () => {
  const r = L.fase2Pares({ cursos, paginasMatriculados: [
    mat("trilha-fundamental-ncl67", [{ id: "a1" }, { id: "a2", is_admin: true }]),
    mat("mentorias-trilha-fundamental-mevclinic-40-turma-69", [{ id: "b1" }, { id: "b2", is_instructor: true }, { id: "b3", is_suspended: true }]),
  ] });
  igual(r.pares, [
    { lw_user_id: "a1", turma: "NCL67", curso_id: "trilha-fundamental-ncl67", papel: "trilha_turma" },
    { lw_user_id: "b1", turma: "NCL69", curso_id: "mentorias-trilha-fundamental-mevclinic-40-turma-69", papel: "mentorias" },
    { lw_user_id: "b1", turma: "NCL69", curso_id: "trilha-fundamental-mevclinic4", papel: "teoria" },
  ]);
});
teste("aluno em duas páginas não duplica; página com erro vira erro", () => {
  const r = L.fase2Pares({ cursos, paginasMatriculados: [
    mat("trilha-fundamental-ncl68", [{ id: "c1" }]),
    mat("trilha-fundamental-ncl68", [{ id: "c1" }, { id: "c2" }]),
    mat("trilha-fundamental-ncl67", null, 500),
  ] });
  igual(r.pares.map((p) => p.lw_user_id), ["c1", "c2"]);
  igual(r.erros, ["LW: matriculados de `trilha-fundamental-ncl67` HTTP 500"]);
});

console.log("fase3Linhas");
const prog = (par, secoes, status) => Object.assign({}, par, status
  ? { statusCode: status, body: { error: "x" } }
  : { statusCode: 200, body: { progress_per_section_unit: secoes } });
const un = (secao, id, nome, tipo, st, rate) => ({ unit_section_name: secao, unit_id: id, unit_name: nome, unit_type: tipo,
  unit_status: st, unit_progress_rate: rate, time_on_unit: 60, unit_duration: 100, score_on_unit: null });
teste("cada aula vira uma linha, com módulo e gravação marcados", () => {
  const par = { lw_user_id: "a1", turma: "NCL67", curso_id: "trilha-fundamental-ncl67", papel: "trilha_turma" };
  const r = L.fase3Linhas({ data_foto: "2026-11-30", respostas: [prog(par, [
    { section_id: "s0", units: [un("Introdução à Trilha Fundamental (Abertura)", "u0", "Gravação - Encontro de Abertura", "video", "completed", 100)] },
    { section_id: "s2", units: [
      un("Módulo 2 - Como AVALIAR em uma consulta de MEV?", "u1", "Aula 1 - Introdução", "video", "not_completed", 40),
      un("Módulo 2 - Como AVALIAR em uma consulta de MEV?", "u2", "Mentoria Avaliar", "googleMeet", "completed", 100),
      un("Módulo 2 - Como AVALIAR em uma consulta de MEV?", "u3", "Gravação Mentoria - Avaliar", "video", "not_completed", 85),
    ] },
  ])] });
  igual(r.linhas.length, 4);
  igual(r.linhas.map((l) => [l.unidade_id, l.modulo_n, l.eh_gravacao]),
    [["u0", 0, true], ["u1", 2, false], ["u2", 2, false], ["u3", 2, true]]);
  igual(r.linhas[3], { data_foto: "2026-11-30", lw_user_id: "a1", turma: "NCL67", curso_id: "trilha-fundamental-ncl67",
    papel: "trilha_turma", secao: "Módulo 2 - Como AVALIAR em uma consulta de MEV?", modulo_n: 2, unidade_id: "u3",
    unidade_titulo: "Gravação Mentoria - Avaliar", unidade_tipo: "video", eh_gravacao: true, status: "not_completed",
    percentual: 85, tempo_s: 60, duracao_s: 100 });
});
teste("resposta com erro não vira linha e é contada", () => {
  const par = { lw_user_id: "a9", turma: "NCL68", curso_id: "trilha-fundamental-ncl68", papel: "trilha_turma" };
  const r = L.fase3Linhas({ data_foto: "2026-11-30", respostas: [prog(par, null, 404)] });
  igual(r.linhas, []);
  igual(r.semResposta, 1);
  igual(r.erros, ["LW: progresso de a9 em `trilha-fundamental-ncl68` HTTP 404"]);
});
teste("nenhum campo pessoal nas linhas", () => {
  const par = { lw_user_id: "a1", turma: "NCL67", curso_id: "c", papel: "trilha_turma", email: "x@y.z", nome: "Fulana" };
  const r = L.fase3Linhas({ data_foto: "2026-11-30", respostas: [prog(par, [{ units: [un("Módulo 1", "u", "Aula", "video", "completed", 100)] }])] });
  verdade(!("email" in r.linhas[0]) && !("nome" in r.linhas[0]), "vazou campo pessoal");
});

console.log("faseLotes / podeApagar");
teste("lotes trocam lw_user_id por user_id e cortam no tamanho", () => {
  const l = { data_foto: "2026-12-02", lw_user_id: "6a01", turma: "NCL67", curso_id: "c", papel: "trilha_turma", secao: "Módulo 1",
    modulo_n: 1, unidade_id: "u", unidade_titulo: "Aula", unidade_tipo: "video", eh_gravacao: false, status: "completed",
    percentual: 100, tempo_s: 5, duracao_s: 5, pacote: { erros: [] } };
  const lotes = L.faseLotes({ linhas: [l, l, l, { vazio: true }], tamanho: 2 });
  igual(lotes.length, 2);
  igual(lotes[0].linhas.length, 2);
  igual(lotes[1].linhas.length, 1);
  igual(lotes[0].linhas[0].user_id, "6a01");
  verdade(!("lw_user_id" in lotes[0].linhas[0]) && !("pacote" in lotes[0].linhas[0]), "campo a mais no lote");
});
teste("sem linhas não há lote", () => igual(L.faseLotes({ linhas: [{ vazio: true }] }).length, 0));
teste("só apaga a foto anterior com rodada inteira", () => {
  verdade(L.podeApagar({ escrever: true, linhas: 10, erros: [] }), "rodada limpa apaga");
  verdade(!L.podeApagar({ escrever: true, linhas: 10, erros: ["LW: progresso HTTP 500"] }), "com erro não apaga");
  verdade(!L.podeApagar({ escrever: true, linhas: 0, erros: [] }), "sem linhas não apaga");
  verdade(!L.podeApagar({ escrever: false, linhas: 10, erros: [] }), "dry-run não apaga");
});

console.log("resumoSecoes / faseGravacoes");
const lin = (turma, curso_id, modulo_n, unidade_id, titulo, tipo) =>
  ({ turma, curso_id, modulo_n, unidade_id, unidade_tipo: tipo || "video", eh_gravacao: L.ehGravacao(titulo, tipo || "video") });
const MC = "mentorias-trilha-fundamental-mevclinic-40-turma-69";
const secoes = L.resumoSecoes([
  lin("NCL67", "trilha-fundamental-ncl67", 2, "g2", "Gravação Mentoria - Avaliar"),
  lin("NCL67", "trilha-fundamental-ncl67", 2, "g2", "Gravação Mentoria - Avaliar"),
  lin("NCL67", "trilha-fundamental-ncl67", 3, "a1", "Aula 1 - Introdução"),
  lin("NCL69", MC, 0, "v0", "Encontro de Abertura"),
  lin("NCL69", MC, 1, "meet", "Mentoria Passo 1", "googleMeet"),
]);
const ment = (turma, modulo_n, mentoria_data, tema) => ({ turma, modulo_n, mentoria_data, tema });
teste("resumo conta gravação por unidade e vídeo sem prefixo só no curso de mentorias", () => {
  igual(secoes["NCL67|2"], { gravacoes: 1, semPrefixo: 0 });
  igual(secoes["NCL67|3"], { gravacoes: 0, semPrefixo: 0 });
  igual(secoes["NCL69|0"], { gravacoes: 0, semPrefixo: 1 });
  verdade(!secoes["NCL69|1"], "atividade do Meet não é vídeo");
});
teste("dentro do prazo (mesmo dia ou dia seguinte) não avisa", () => {
  const ms = [ment("NCL69", 0, "2026-12-01", "Abertura"), ment("NCL69", 0, "2026-12-02", "Abertura")];
  igual(L.faseGravacoes({ data_foto: "2026-12-02", turmas: ["NCL69"], secoes, mentorias: ms }), []);
});
teste("passou do prazo sem gravação avisa uma vez por mentoria e sugere renomear", () => {
  const ms = [ment("NCL69", 0, "2026-11-30", "Abertura"), ment("NCL69", 0, "2026-11-30", "Abertura")];
  igual(L.faseGravacoes({ data_foto: "2026-12-02", turmas: ["NCL69"], secoes, mentorias: ms }),
    ['🎥 NCL69 · Abertura (30/11): sem gravação na LW há 2 dias — a seção tem 1 vídeo sem "Gravação" no começo do título: é só renomear']);
});
teste("sem vídeo nenhum na seção avisa sem a dica", () => {
  const r = L.faseGravacoes({ data_foto: "2026-12-02", turmas: ["NCL67"], secoes, mentorias: [ment("NCL67", 3, "2026-11-17", "Como prescrever")] });
  igual(r, ["🎥 NCL67 · Como prescrever (17/11): sem gravação na LW há 15 dias"]);
});
teste("com gravação ou turma fora da foto não avisa", () => {
  const ms = [ment("NCL67", 2, "2026-11-05", "Como avaliar"), ment("NCL70", 0, "2026-11-01", "Abertura")];
  igual(L.faseGravacoes({ data_foto: "2026-12-02", turmas: ["NCL67"], secoes, mentorias: ms }), []);
});

console.log("fase4Fecha / faseErro");
teste("com erro na gravação avisa que a foto anterior ficou", () => {
  const r = L.fase4Fecha({ data_foto: "2026-12-02", escrever: true, linhas: 10, pares: 2, turmas: ["NCL67"], erros: ["x"], avisos: [] })[0];
  verdade(r.textoAlerta.indexOf("foto anterior ficou") > 0, r.textoAlerta);
});
teste("rodada limpa não alerta", () => {
  const r = L.fase4Fecha({ data_foto: "2026-11-30", escrever: true, linhas: 10, pares: 2, turmas: ["NCL67"], gravacoes: 3, erros: [], avisos: [] })[0];
  igual(r.textoAlerta, "");
  igual(r.resumo, "10 linhas · 2 pares aluno × curso · turmas: NCL67 · gravações: 3");
});
teste("rodada sem linhas alerta", () => {
  const r = L.fase4Fecha({ data_foto: "2026-11-30", escrever: false, linhas: 0, pares: 0, turmas: [], erros: [], avisos: [] })[0];
  verdade(r.textoAlerta.indexOf("nenhuma linha") > 0, r.textoAlerta);
  verdade(r.textoAlerta.indexOf("dry-run") > 0, "dry-run aparece no alerta");
});
teste("erro do n8n vira texto de alerta", () => {
  igual(L.faseErro({ erro: { execution: { lastNodeExecuted: "LW · progresso", error: { message: "timeout" } } } })[0].textoAlerta,
    ":rotating_light: *Progresso LW* quebrou no nó `LW · progresso`: timeout");
});

console.log(`\n${ok} passaram · ${falhou} falharam`);
process.exit(falhou ? 1 : 0);
