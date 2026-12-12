// Progresso por aula da LearnWorlds → tabela (n8n por enquanto; Supabase depois).
//
// Uma linha por aluno × aula, com a foto do dia. Serve para:
//   - fase 3: a falta é compensada se o aluno assistiu à gravação da mentoria;
//   - fase 2: o que falta do módulo antes da próxima mentoria;
//   - fase 4: o trecho "plataforma" na entrada do rascunho da IA.
//
// Os nós Code do n8n são GERADOS deste arquivo por build.py. Não edite no n8n:
// edite aqui, rode roda-teste.py e regere.
//
// Dois formatos de curso (conferido em 30/11/2026):
//   - NCL67 e NCL68: um curso por turma (trilha-fundamental-ncl67), teoria e
//     gravação na mesma seção "Módulo N"; a abertura é a seção "(Abertura)".
//   - NCL69 em diante: curso só de mentorias (mentorias-trilha-fundamental-...-turma-69),
//     seções "Passo N"; a teoria fica num curso compartilhado
//     (trilha-fundamental-mevclinic4), também em "Módulo N".
// A turma de cada curso vem dos grupos de usuários da LW (tag mevclinic, título "NCL 69").
// Nenhum dado pessoal sai daqui: só o id do aluno na LW, sem nome nem e-mail.

const CONFIG = {
  TAG_GRUPO: "mevclinic",
  RE_TURMA: /^\s*NCL\s*(\d{2,3})\s*$/i,          // "NCL 69", "NCL68"; "NCL 27-01-26" fica de fora
  RE_CURSO_TURMA: /^trilha-fundamental-ncl\d+$/,   // formato antigo: um curso por turma
  RE_CURSO_MENTORIAS: /^mentorias-trilha-fundamental-/,
  RE_CURSO_TEORIA: /^trilha-fundamental-mevclinic/,
  RE_GRAVACAO: /^\s*grava[çc][ãa]o\b/i,
  PRAZO_GRAVACAO_DIAS: 1,   // padrão: a gravação sobe no mesmo dia da mentoria ou no seguinte
};

function corpoDe(r) { return r && r.body !== undefined ? r.body : r; }
function statusDe(r) { return r && r.statusCode !== undefined ? Number(r.statusCode) : 200; }
function dataSP(d) { return new Date(d.getTime() - 3 * 3600 * 1000).toISOString().slice(0, 10); }

// "Módulo 3 - ..." → 3 · "Passo 0 - ..." → 0 · "... (Abertura)" → 0 · resto → null
function moduloDe(secao) {
  const s = String(secao || "");
  const m = s.match(/^\s*(?:m[óo]dulo|passo)\s+(\d+)/i);
  if (m) return Number(m[1]);
  if (/\(abertura\)/i.test(s)) return 0;
  return null;
}

function ehGravacao(titulo, tipo) {
  return /video/i.test(String(tipo || "")) && CONFIG.RE_GRAVACAO.test(String(titulo || ""));
}

function fase0Modo(e) {
  return [{ escrever: e.escrever === true, data_foto: dataSP(e.agora) }];
}

// Grupos da LW → um item por curso da turma (o que tem as mentorias/gravações).
// Turma sem curso próprio ainda (NCL70, NCL71 em 30/11) fica de fora até ganhar um.
function fase1Cursos(e) {
  const erros = [], avisos = [];
  const porTurma = {};
  for (const pg of e.paginasGrupos || []) {
    if (statusDe(pg) !== 200) { erros.push(`LW: grupos de usuários HTTP ${statusDe(pg)}`); continue; }
    for (const g of (corpoDe(pg) || {}).data || []) {
      const tags = (g.tags || []).map((t) => String(t).toLowerCase());
      if (tags.indexOf(CONFIG.TAG_GRUPO) < 0) continue;
      const m = String(g.title || "").match(CONFIG.RE_TURMA);
      if (!m) continue;
      const turma = "NCL" + m[1];
      const cursos = ((g.products || {}).courses) || [];
      const proprio = cursos.filter((c) => CONFIG.RE_CURSO_TURMA.test(c) || CONFIG.RE_CURSO_MENTORIAS.test(c));
      if (!proprio.length) continue;
      if (proprio.length > 1) avisos.push(`${turma}: mais de um curso da turma (${proprio.join(", ")}); usei o primeiro`);
      if (porTurma[turma]) { avisos.push(`${turma}: dois grupos com o mesmo número; usei o primeiro`); continue; }
      const curso = proprio[0];
      const formato = CONFIG.RE_CURSO_MENTORIAS.test(curso) ? "mentorias" : "trilha_turma";
      const teoria = formato === "mentorias" ? (cursos.find((c) => CONFIG.RE_CURSO_TEORIA.test(c)) || null) : null;
      if (formato === "mentorias" && !teoria) avisos.push(`${turma}: curso de mentorias sem curso de teoria no grupo`);
      porTurma[turma] = { turma, curso_id: curso, formato, curso_teoria: teoria };
    }
  }
  const itens = Object.keys(porTurma).sort().map((t) => porTurma[t]);
  if (!itens.length) erros.push("nenhuma turma com curso próprio encontrada nos grupos da LW");
  return { itens, erros, avisos };
}

// Matriculados (páginas, cada uma com o curso que a pediu) → pares aluno × curso.
// No formato novo, cada aluno também entra no curso compartilhado de teoria.
function fase2Pares(e) {
  const erros = [];
  const cursos = {};
  for (const c of e.cursos || []) cursos[c.curso_id] = c;
  const vistos = {};
  const pares = [];
  for (const pg of e.paginasMatriculados || []) {
    const c = cursos[pg.curso_id];
    if (!c) continue;
    if (statusDe(pg) !== 200) { erros.push(`LW: matriculados de \`${pg.curso_id}\` HTTP ${statusDe(pg)}`); continue; }
    for (const u of (corpoDe(pg) || {}).data || []) {
      if (!u || !u.id || u.is_admin || u.is_instructor || u.is_suspended) continue;
      const alvos = [{ curso_id: c.curso_id, papel: c.formato }];
      if (c.curso_teoria) alvos.push({ curso_id: c.curso_teoria, papel: "teoria" });
      for (const a of alvos) {
        const k = u.id + "|" + a.curso_id;
        if (vistos[k]) continue;
        vistos[k] = true;
        pares.push({ lw_user_id: u.id, turma: c.turma, curso_id: a.curso_id, papel: a.papel });
      }
    }
  }
  return { pares, erros };
}

// Respostas de progresso (cada uma com o par que a pediu) → linhas da tabela.
function fase3Linhas(e) {
  const linhas = [], erros = [];
  let semResposta = 0;
  for (const r of e.respostas || []) {
    if (!r.lw_user_id) continue;
    if (statusDe(r) !== 200) {
      semResposta++;
      if (erros.length < 5) erros.push(`LW: progresso de ${r.lw_user_id} em \`${r.curso_id}\` HTTP ${statusDe(r)}`);
      continue;
    }
    for (const s of (corpoDe(r) || {}).progress_per_section_unit || []) {
      for (const u of s.units || []) {
        const secao = String(u.unit_section_name || "").trim();
        linhas.push({
          data_foto: e.data_foto,
          lw_user_id: r.lw_user_id,
          turma: r.turma,
          curso_id: r.curso_id,
          papel: r.papel,
          secao,
          modulo_n: moduloDe(secao),
          unidade_id: u.unit_id,
          unidade_titulo: String(u.unit_name || "").trim(),
          unidade_tipo: u.unit_type || "",
          eh_gravacao: ehGravacao(u.unit_name, u.unit_type),
          status: u.unit_status || "",
          percentual: Number(u.unit_progress_rate || 0),
          tempo_s: Number(u.time_on_unit || 0),
          duracao_s: Number(u.unit_duration || 0),
        });
      }
    }
  }
  if (semResposta > 5) erros.push(`… e mais ${semResposta - 5} respostas de progresso com erro`);
  return { linhas, erros, semResposta };
}

// Lotes para o upsert no Supabase (public.lw_progresso_aula): lw_user_id vira user_id.
function faseLotes(e) {
  const tam = e.tamanho || 500;
  const linhas = (e.linhas || []).filter((l) => l && l.unidade_id).map((l) => ({
    data_foto: l.data_foto, user_id: l.lw_user_id, turma: l.turma, curso_id: l.curso_id, papel: l.papel,
    secao: l.secao, modulo_n: l.modulo_n, unidade_id: l.unidade_id, unidade_titulo: l.unidade_titulo,
    unidade_tipo: l.unidade_tipo, eh_gravacao: l.eh_gravacao, status: l.status, percentual: l.percentual,
    tempo_s: l.tempo_s, duracao_s: l.duracao_s,
  }));
  const lotes = [];
  for (let i = 0; i < linhas.length; i += tam) lotes.push({ linhas: linhas.slice(i, i + tam) });
  return lotes;
}

// Só apaga a foto anterior se a de hoje veio inteira: sem erro nenhum e com linhas.
// Senão, quem falhou fica com a linha antiga, que ainda vale (conclusão não volta atrás).
function podeApagar(e) {
  return e.escrever === true && (e.linhas || 0) > 0 && !(e.erros || []).length;
}

// Por turma × seção: quantas gravações e quantos vídeos sem o prefixo "Gravação" no curso de
// mentorias (formato novo, onde a seção só tem mentoria: vídeo sem prefixo é gravação mal nomeada).
function resumoSecoes(linhas) {
  const s = {};
  for (const l of linhas || []) {
    if (!l || l.modulo_n == null || !/video/i.test(String(l.unidade_tipo || ""))) continue;
    const k = l.turma + "|" + l.modulo_n;
    const x = s[k] || (s[k] = { gravacoes: {}, semPrefixo: {} });
    if (l.eh_gravacao) x.gravacoes[l.unidade_id] = true;
    else if (CONFIG.RE_CURSO_MENTORIAS.test(String(l.curso_id || ""))) x.semPrefixo[l.unidade_id] = true;
  }
  const out = {};
  for (const k of Object.keys(s)) {
    out[k] = { gravacoes: Object.keys(s[k].gravacoes).length, semPrefixo: Object.keys(s[k].semPrefixo).length };
  }
  return out;
}

// Mentoria que passou do prazo sem gravação na seção dela vira aviso no Slack.
// mentorias: linhas de public.presencas_mentoria (uma por aluno; aqui vira uma por mentoria).
function faseGravacoes(e) {
  const prazo = e.prazoDias == null ? CONFIG.PRAZO_GRAVACAO_DIAS : e.prazoDias;
  const hoje = Date.parse(e.data_foto + "T00:00:00Z");
  const turmas = {};
  for (const t of e.turmas || []) turmas[t] = true;
  const vistas = {};
  const ms = [];
  for (const m of e.mentorias || []) {
    if (!m || !m.turma || !m.mentoria_data || m.modulo_n == null || !turmas[m.turma]) continue;
    const k = m.turma + "|" + m.modulo_n + "|" + m.mentoria_data;
    if (vistas[k]) continue;
    vistas[k] = true;
    ms.push(m);
  }
  ms.sort((a, b) => (a.turma + a.mentoria_data < b.turma + b.mentoria_data ? -1 : 1));
  const avisos = [];
  for (const m of ms) {
    const dias = Math.round((hoje - Date.parse(String(m.mentoria_data).slice(0, 10) + "T00:00:00Z")) / 86400000);
    if (!(dias > prazo)) continue;
    const s = (e.secoes || {})[m.turma + "|" + m.modulo_n] || { gravacoes: 0, semPrefixo: 0 };
    if (s.gravacoes > 0) continue;
    const d = String(m.mentoria_data);
    const quando = d.slice(8, 10) + "/" + d.slice(5, 7);
    const dica = s.semPrefixo
      ? ` — a seção tem ${s.semPrefixo} vídeo sem "Gravação" no começo do título: é só renomear`
      : "";
    avisos.push(`🎥 ${m.turma} · ${m.tema || "mentoria " + m.modulo_n} (${quando}): sem gravação na LW há ${dias} dias${dica}`);
  }
  return avisos;
}

// Fecho da rodada: resumo e, se algo deu errado, texto do alerta.
function fase4Fecha(e) {
  const erros = [].concat(e.erros || []);
  const avisos = [].concat(e.avisos || []);
  const n = e.linhas || 0;
  if (!n) erros.push("a rodada não produziu nenhuma linha de progresso");
  if (e.escrever && erros.length) avisos.push("a foto anterior ficou no Supabase por causa dos erros acima");
  const turmas = (e.turmas || []).join(", ");
  const resumo = `${n} linhas · ${e.pares || 0} pares aluno × curso · turmas: ${turmas || "nenhuma"} · gravações: ${e.gravacoes || 0}`;
  const textoAlerta = erros.length || avisos.length
    ? `:warning: *Progresso LW* (${e.data_foto}${e.escrever ? "" : ", dry-run"}): ${resumo}\n` +
      erros.map((x) => "• " + x).join("\n") + (erros.length && avisos.length ? "\n" : "") +
      avisos.map((x) => "• ℹ️ " + x).join("\n")
    : "";
  return [{ resumo, textoAlerta, apagaAntesDe: e.data_foto, escrever: e.escrever === true }];
}

function faseErro(e) {
  const x = e.erro || {};
  const ex = x.execution || {};
  const nome = ex.lastNodeExecuted || "?";
  const msg = ((ex.error || {}).message) || "sem mensagem";
  return [{ textoAlerta: `:rotating_light: *Progresso LW* quebrou no nó \`${nome}\`: ${msg}` }];
}

if (typeof module !== "undefined") {
  module.exports = {
    CONFIG, moduloDe, ehGravacao, fase0Modo, fase1Cursos, fase2Pares, fase3Linhas, faseLotes, podeApagar, resumoSecoes, faseGravacoes, fase4Fecha, faseErro,
  };
}
