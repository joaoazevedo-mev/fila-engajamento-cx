// Planejador: fatos do aluno → plano da mensagem. Código determinístico, sem modelo.
//
// O plano diz O QUE a mensagem faz (pedido principal, complemento, o que pode ser citado, link, prazo,
// pontos do formulário). O modelo só escreve. As regras estão em regras.js.
//
// Fatos (formato de entrada do planejador; em produção vêm de fatosDeTabelas, no eval do casos_v4.json):
// { turma, hoje: "AAAA-MM-DD", inicio_turma, motivos: [...], ultima_atividade, onboarding_concluido: bool,
//   mentorias: [{ data, modulo, tema, situacao }],   // só as que já aconteceram
//   gravacoes: { "<módulo>": "assistida" | "sem_visualizacao" | "indisponivel" },
//   modulos:   { "<módulo>": "nenhuma" | "poucas" | "metade" | "maior_parte" | "quase" | "completo" },
//   proxima_mentoria: { data, modulo, tema } | null, perfil: { principal_barreira, ... } | null }
// situacao: presente | faltou | falta_nao_confirmada | sem_registro | gravacao_assistida

function diasEntre(de, ate) {
  const p = (s) => String(s).slice(0, 10).split("-").map(Number);
  const [a1, m1, d1] = p(de), [a2, m2, d2] = p(ate);
  return Math.round((Date.UTC(a2, m2 - 1, d2) - Date.UTC(a1, m1 - 1, d1)) / 86400000);
}
function dataCurta(d, hoje) {
  const [a, m, dia] = String(d).slice(0, 10).split("-");
  return String(hoje).slice(0, 4) === a ? `${dia}/${m}` : `${dia}/${m}/${a}`;
}
function faixaCodigo(feitas, total) {
  if (!feitas) return "nenhuma";
  if (feitas >= total) return "completo";
  const f = feitas / total;
  return f < 0.35 ? "poucas" : f < 0.65 ? "metade" : f < 0.9 ? "maior_parte" : "quase";
}
const DESCRICAO_FAIXA = {
  nenhuma: "ainda sem aulas concluídas", poucas: "com poucas aulas concluídas", metade: "com cerca de metade das aulas concluídas",
  maior_parte: "com a maior parte das aulas concluída", quase: "quase concluído", completo: "concluído",
};
function nomeMentoria(m) {
  if (Number(m.modulo) === 0) return "o Encontro de Abertura";
  return "a mentoria " + (m.tema || "do Módulo " + m.modulo);
}
function aoA(nome) {
  return String(nome).replace(/^a /, "à ").replace(/^o /, "ao ");
}
function deA(nome) {
  return String(nome).replace(/^a /, "da ").replace(/^o /, "do ");
}
function nomeModulo(n) {
  const t = REGRAS.TEMA_MODULO[n];
  return `o Módulo ${n}` + (t ? ` (${t})` : "");
}

// ── Produção: linhas das tabelas → fatos ───────────────────────────────────────
// t: { ticket, sinais, perfil, turma (linha de turmas_notion), mentorias (presencas_mentoria), progresso (lw_progresso_aula), hoje }
function fatosDeTabelas(t) {
  const hoje = t.hoje;
  const tk = t.ticket || {}, s = t.sinais || {};
  const prog = (t.progresso || []).filter((l) => l && l.unidade_id);
  const vistas = {}, ms = [];
  for (const m of t.mentorias || []) {
    if (!m || !m.mentoria_data || m.modulo_n == null) continue;
    const k = m.modulo_n + "|" + m.mentoria_data;
    if (vistas[k]) continue;
    vistas[k] = true;
    ms.push(m);
  }
  ms.sort((a, b) => (a.mentoria_data < b.mentoria_data ? -1 : 1));
  const passadas = ms.filter((m) => String(m.mentoria_data).slice(0, 10) <= hoje);
  const mentorias = passadas.map((m) => ({
    data: String(m.mentoria_data).slice(0, 10), modulo: m.modulo_n, tema: m.tema || null,
    situacao: m.presente === true ? "presente"
      : m.gravacao_assistida === true ? "gravacao_assistida"
      : m.presente === false ? (m.confirmado === false ? "falta_nao_confirmada" : "faltou")
      : "sem_registro",
  }));
  const gravacoes = {};
  for (const m of mentorias) {
    if (m.situacao === "presente") continue;
    const g = prog.filter((l) => l.eh_gravacao && l.modulo_n === m.modulo);
    gravacoes[m.modulo] = m.situacao === "gravacao_assistida" || g.some((l) => l.status === "completed") ? "assistida"
      : g.length ? "sem_visualizacao" : "indisponivel";
  }
  const futura = ms.find((m) => String(m.mentoria_data).slice(0, 10) > hoje);
  const proxima = s.proxima_mentoria_date
    ? { data: String(s.proxima_mentoria_date).slice(0, 10), modulo: s.proxima_mentoria_modulo, tema: s.proxima_mentoria_tema || null }
    : futura ? { data: String(futura.mentoria_data).slice(0, 10), modulo: futura.modulo_n, tema: futura.tema || null } : null;
  let limite = 1;
  for (const m of mentorias) limite = Math.max(limite, m.modulo);
  if (proxima && proxima.modulo != null) limite = Math.max(limite, proxima.modulo);
  const modulos = {};
  for (let n = 1; n <= limite; n++) {
    const u = {};
    for (const l of prog) {
      if (l.modulo_n !== n || l.eh_gravacao || String(l.unidade_tipo || "") !== REGRAS.TEORIA_UNIDADE_TIPO) continue;
      u[l.unidade_id] = u[l.unidade_id] || l.status === "completed" || Number(l.percentual) >= REGRAS.TEORIA_CONCLUIDA_PCT;
    }
    const ids = Object.keys(u);
    if (ids.length) modulos[n] = faixaCodigo(ids.filter((id) => u[id]).length, ids.length);
  }
  const p = t.perfil;
  let perfil = null;
  if (p && p.respondido_em) {
    const limpa = (x) => (x == null ? "" : String(x).replace(/[\[\]"]/g, "").replace(/\s*[;,]\s*/g, ", ").trim());
    perfil = {};
    const campos = { principal_barreira: p.principal_barreira, apoio_desejado: p.apoio_desejado,
      objetivo_clinico: p.objetivo_clinico_12m, barreiras: p.barreiras, razao_entrar: p.razao_entrar };
    for (const k of Object.keys(campos)) if (limpa(campos[k])) perfil[k] = limpa(campos[k]);
    if (!Object.keys(perfil).length) perfil = null;
  }
  return {
    turma: tk.cohort || s.cohort || null, hoje,
    inicio_turma: t.turma && t.turma.inicio_date ? String(t.turma.inicio_date).slice(0, 10) : null,
    motivos: tk.motivos || [], ultima_atividade: s.last_active_date || null,
    onboarding_concluido: s.onboarding_stage === "fim",
    mentorias, gravacoes, modulos, proxima_mentoria: proxima, perfil,
  };
}

// ── O plano ────────────────────────────────────────────────────────────────────
function pendencias(f) {
  // Itens pendentes na ordem da trilha: em cada módulo, a gravação da mentoria perdida e depois a teoria.
  const itens = [];
  const mods = new Set(Object.keys(f.modulos || {}).map(Number));
  for (const m of f.mentorias || []) if (m.modulo >= 0) mods.add(m.modulo);  // 0 = Encontro de Abertura
  for (const n of Array.from(mods).sort((a, b) => a - b)) {
    for (const m of f.mentorias || []) {
      if (m.modulo !== n || m.situacao === "presente") continue;
      if ((f.gravacoes || {})[n] !== "sem_visualizacao") continue;
      itens.push({ tipo: "gravacao", modulo: n, mentoria: nomeMentoria(m), data: m.data, falta_confirmada: m.situacao === "faltou" });
    }
    const fx = (f.modulos || {})[n];
    if (fx && fx !== "completo") itens.push({ tipo: "modulo", modulo: n, faixa: fx });
  }
  return itens;
}
function descreveItem(it) {
  if (it.tipo === "gravacao") return `assistir à gravação ${deA(it.mentoria)} na plataforma`;
  if (it.faixa === "nenhuma") return `começar as aulas ${aoA(nomeModulo(it.modulo)).replace(/^ao /, "do ")}`;
  return `avançar nas aulas ${aoA(nomeModulo(it.modulo)).replace(/^ao /, "do ")}, que está ${DESCRICAO_FAIXA[it.faixa]}`;
}
function contextoGravacao(it, hoje) {
  const c = [];
  c.push(it.falta_confirmada
    ? `o aluno não foi ${aoA(it.mentoria)} (${dataCurta(it.data, hoje)})`
    : `ainda não há registro de presença do aluno ${aoA(it.mentoria).replace(/^à /, "na ").replace(/^ao /, "no ")} (${dataCurta(it.data, hoje)}): não diga que ele faltou`);
  c.push("a plataforma não registra essa gravação como assistida, mas pode não ter registrado (ex.: assistida pelo celular): sem explicar isso ao aluno, deixe espaço, uma vez, para ele dizer que já assistiu");
  return c;
}

function planejar(f) {
  const hoje = f.hoje;
  const motivos = f.motivos || [];
  const passadas = (f.mentorias || []).slice().sort((a, b) => (a.data < b.data ? -1 : 1));
  const prox = f.proxima_mentoria && f.proxima_mentoria.data && diasEntre(hoje, f.proxima_mentoria.data) >= 0 ? f.proxima_mentoria : null;
  const pend = pendencias(f);
  const plano = {
    regras: REGRAS.VERSAO, turma: f.turma, tipo: null, tom: "padrao",
    pedido: null, complemento: null, contexto: [],
    pode_citar: { mentorias: [], datas: [] }, link: REGRAS.LINK, prazo: REGRAS.PRAZO.padrao,
    perfil: null, tema_perfil: null, falta_nao_confirmada: false,
  };
  const cita = (mentoria, data) => {
    if (mentoria && plano.pode_citar.mentorias.indexOf(mentoria) < 0) plano.pode_citar.mentorias.push(mentoria);
    if (data && plano.pode_citar.datas.indexOf(dataCurta(data, hoje)) < 0) plano.pode_citar.datas.push(dataCurta(data, hoje));
  };
  const usaItem = (it, onde) => {
    plano[onde] = { o_que: descreveItem(it) };
    if (it.tipo === "gravacao") {
      cita(it.mentoria, it.data);
      plano.contexto = plano.contexto.concat(contextoGravacao(it, hoje));
      if (!it.falta_confirmada) plano.falta_nao_confirmada = true;
    }
    return it;
  };
  const presentes = passadas.filter((m) => m.situacao === "presente" && m.modulo >= 1);
  const nadaFeito = !presentes.length && !Object.keys(f.modulos || {}).some((k) => f.modulos[k] !== "nenhuma")
    && !Object.keys(f.gravacoes || {}).some((k) => f.gravacoes[k] === "assistida");
  const faltas = passadas.filter((m) => m.situacao === "faltou" || m.situacao === "falta_nao_confirmada").length;
  const abertura = passadas.find((m) => m.modulo === 0)
    || (prox && prox.modulo === 0 ? { data: prox.data, modulo: 0 } : null)
    || (f.inicio_turma ? { data: f.inicio_turma, modulo: 0 } : null);
  const turmaFutura = f.inicio_turma && diasEntre(hoje, f.inicio_turma) > 0;

  const aplica = {
    onboarding: () => !f.onboarding_concluido,
    acolher: () => motivos.indexOf("inativo_30d") >= 0 || (faltas >= REGRAS.FALTAS_ACUMULADAS && nadaFeito),
    // ticket verde (conteudo_pendente) abre 3 dias ÚTEIS antes: pode estar a mais de DIAS_EM_BREVE dias corridos
    preventivo: () => prox && prox.modulo >= 1
      && (motivos.indexOf("conteudo_pendente") >= 0 || diasEntre(hoje, prox.data) <= REGRAS.DIAS_EM_BREVE)
      && (f.modulos || {})[prox.modulo] !== "completo",
    gravacao: () => motivos.indexOf("falta_mentoria") >= 0 && pend.some((i) => i.tipo === "gravacao"),
    retomar: () => (motivos.indexOf("inativo_14d") >= 0 || motivos.indexOf("falta_mentoria") >= 0) && pend.length > 0,
    espera: () => turmaFutura,
  };
  plano.tipo = REGRAS.PRIORIDADE.find((t) => aplica[t]()) || "conversa";

  if (plano.tipo === "onboarding") {
    plano.pedido = { o_que: "concluir os passos do onboarding na plataforma, que é o que libera o conteúdo do curso" };
    plano.contexto.push("o onboarding é o conteúdo prévio do Encontro de Abertura");
    if (abertura && diasEntre(hoje, abertura.data) > 0) {
      if (diasEntre(hoje, abertura.data) <= REGRAS.DIAS_EM_BREVE) {
        plano.contexto.push(`o Encontro de Abertura é em ${dataCurta(abertura.data, hoje)}: concluir o onboarding é o que prepara o aluno para participar`);
        cita("o Encontro de Abertura", abertura.data);
        plano.prazo = REGRAS.PRAZO.onboarding_encontro;
      }
    } else if (abertura) {
      const a = passadas.find((m) => m.modulo === 0);
      if (a && a.situacao === "presente") plano.contexto.push("o aluno foi ao Encontro de Abertura");
      else if (a && (f.gravacoes || {})[0] === "sem_visualizacao") {
        plano.complemento = { o_que: "depois do onboarding, assistir à gravação do Encontro de Abertura na plataforma" };
        cita("o Encontro de Abertura", a.data);
        plano.contexto = plano.contexto.concat(contextoGravacao(
          { mentoria: "o Encontro de Abertura", data: a.data, falta_confirmada: a.situacao === "faltou" }, hoje));
        if (a.situacao !== "faltou") plano.falta_nao_confirmada = true;
      }
    }
    plano.contexto.push("não peça módulos nem cite outras mentorias");
  } else if (plano.tipo === "acolher") {
    plano.tom = "acolher";
    const primeiro = nadaFeito || !pend.length ? { tipo: "modulo", modulo: 1, faixa: "nenhuma" } : pend[0];
    usaItem(primeiro, "pedido");
    if (nadaFeito) plano.pedido.o_que = "um único passo pequeno: começar pela primeira aula do Módulo 1";
    else plano.pedido.o_que = "um único passo pequeno: " + plano.pedido.o_que;
    plano.contexto.push("acolha primeiro: mostre interesse em como o aluno está e se algo está atrapalhando, e que pode contar com você; não liste o que ficou para trás. A pergunta do fim pode juntar as duas coisas (como ele está e se topa o primeiro passo)");
  } else if (plano.tipo === "preventivo") {
    const fx = (f.modulos || {})[prox.modulo] || "nenhuma";
    plano.pedido = { o_que: `${fx === "nenhuma" ? "começar" : "concluir"} as aulas ${aoA(nomeModulo(prox.modulo)).replace(/^ao /, "do ")} antes ${deA(nomeMentoria(prox))}, para aproveitar a discussão` };
    cita(nomeMentoria(prox), prox.data);
    plano.contexto.push(`${nomeMentoria(prox)} é em ${dataCurta(prox.data, hoje)} (${diasEntre(hoje, prox.data) === 0 ? "hoje" : diasEntre(hoje, prox.data) === 1 ? "amanhã" : "em " + diasEntre(hoje, prox.data) + " dias"})`);
    plano.contexto.push(`${nomeModulo(prox.modulo)} está ${DESCRICAO_FAIXA[fx]}`);
    plano.contexto.push("ofereça ajuda, não cobre: o aluno ainda tem tempo");
    plano.prazo = REGRAS.PRAZO.preventivo;
    plano.tema_perfil = REGRAS.TEMA_MODULO[prox.modulo] || null;
  } else if (plano.tipo === "gravacao") {
    const gravs = pend.filter((i) => i.tipo === "gravacao");
    const g = usaItem(gravs[0], "pedido");
    // teoria "quase" concluída conta como em dia: não vira complemento
    // o Encontro de Abertura (módulo 0) não tem teoria própria: o complemento é o Módulo 1
    const modTeoria = g.modulo === 0 ? 1 : g.modulo;
    const teoria = pend.find((i) => i.tipo === "modulo" && i.modulo === modTeoria && ["nenhuma", "poucas", "metade"].indexOf(i.faixa) >= 0);
    if (gravs[1]) usaItem(gravs[1], "complemento");
    else if (teoria) plano.complemento = { o_que: "se der, " + descreveItem(teoria) };
    else plano.contexto.push(`a teoria ${g.modulo === 0 ? "do Módulo 1" : "desse módulo"} está em dia: fale só da gravação`);
    plano.tema_perfil = REGRAS.TEMA_MODULO[g.modulo] || null;
  } else if (plano.tipo === "retomar") {
    plano.tom = "retomar";
    const it = usaItem(pend[0], "pedido");
    plano.contexto.push("entenda o que está acontecendo e proponha esse passo pequeno para retomar");
    plano.tema_perfil = REGRAS.TEMA_MODULO[it.modulo] || null;
  } else if (plano.tipo === "espera") {
    plano.pedido = { o_que: "perguntar se o aluno quer começar agora as aulas teóricas, que já estão liberadas" };
    plano.contexto.push(`a turma começa em ${dataCurta(f.inicio_turma, hoje)}`);
    plano.contexto.push("pergunte, não empurre; nunca ofereça a opção de esperar a turma começar");
    cita(null, f.inicio_turma);
    plano.prazo = REGRAS.PRAZO.espera;
    plano.tema_perfil = "a formação em geral";
  } else {
    plano.pedido = { o_que: "saber como o aluno está e se precisa de ajuda com algo na formação" };
    plano.link = null;
  }

  // presença em mentoria anterior: fato positivo que a líder pode reconhecer (sem data)
  if (plano.tipo === "gravacao" || plano.tipo === "retomar") {
    const ult = presentes[presentes.length - 1];
    if (ult) { plano.contexto.push(`o aluno foi ${aoA(nomeMentoria(ult))}`); cita(nomeMentoria(ult), null); }
  }
  if (REGRAS.PERSONALIZA[plano.tipo] && f.perfil) {
    const p = {};
    for (const [k, rotulo] of REGRAS.PERFIL_CAMPOS) if (f.perfil[k]) p[rotulo] = f.perfil[k];
    if (Object.keys(p).length) plano.perfil = p;
  }
  if (!plano.perfil) plano.tema_perfil = null;
  return plano;
}

// ── Entrada do escritor: o plano em texto, mais o retorno da tentativa anterior ─────
function entradaEscritor(plano, anterior) {
  const l = [];
  l.push(`Turma: ${plano.turma}`);
  l.push(`Tom: ${{ padrao: "próximo e leve", acolher: "acolhedor: primeiro o aluno, depois o conteúdo", retomar: "próximo, curioso sobre o que aconteceu, sem cobrança" }[plano.tom] || plano.tom}`);
  l.push(`Pedido principal: ${plano.pedido.o_que}.`);
  l.push(`Complemento: ${plano.complemento ? plano.complemento.o_que + " (no máximo uma frase)" : "nenhum"}.`);
  if (plano.contexto.length) l.push("Contexto:\n" + plano.contexto.map((c) => "- " + c).join("\n"));
  const cit = [].concat(plano.pode_citar.mentorias, plano.pode_citar.datas.map((d) => "a data " + d));
  l.push(`Pode citar (e mais nenhuma mentoria ou data): ${cit.length ? cit.join("; ") : "nenhuma mentoria nem data"}.`);
  l.push(`Link: ${plano.link || "não use link"}`);
  l.push(`Pergunta final: uma só, sobre o pedido principal (não junte o complemento nela), ${plano.prazo ? "com o prazo \"" + plano.prazo + "\"" : "sem prazo"}`);
  if (plano.perfil) {
    l.push(`Formulário de perfil (use no máximo um ponto, parafraseado, e só se tiver ligação direta com ${plano.tema_perfil}; se não tiver, não use): ` +
      Object.keys(plano.perfil).map((k) => `${k} = ${plano.perfil[k]}`).join("; "));
  } else l.push("Formulário de perfil: não use.");
  if (anterior && anterior.texto && anterior.problemas && anterior.problemas.length) {
    l.push(`\nSua versão anterior foi reprovada:\n"${anterior.texto}"\nCorrija: ${anterior.problemas.join("; ")}. Reescreva a mensagem inteira.`);
  }
  return l.join("\n");
}
