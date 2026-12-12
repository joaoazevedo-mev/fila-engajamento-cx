import { workflow, node, trigger, ifElse, sticky, expr } from '@n8n/workflow-sdk';

const gatilhoDiario = trigger({
  type: 'n8n-nodes-base.scheduleTrigger', version: 1.2,
  config: { name: 'Todo dia às 4h30', position: [-200, 0],
    parameters: { rule: { interval: [{ field: 'cronExpression', expression: '30 4 * * *' }] } } },
  output: [{}],
});
const gatilhoManual = trigger({
  type: 'n8n-nodes-base.manualTrigger', version: 1,
  config: { name: 'Rodar agora (dry-run)', position: [-200, 200] },
  output: [{}],
});

const modo = node({
  type: 'n8n-nodes-base.code', version: 2,
  config: { name: "⚙️ Modo", position: [20, 100],
    parameters: { mode: 'runOnceForAllItems', language: 'javaScript', jsCode: "// GERADO de src/n8n/progresso-lw/progresso-lw.js por build.py.\n// NÃO EDITE AQUI: edite a fonte, rode roda-teste.py e regere.\nfunction dataSP(d) { return new Date(d.getTime() - 3 * 3600 * 1000).toISOString().slice(0, 10); }\nfunction fase0Modo(e) {\n  return [{ escrever: e.escrever === true, data_foto: dataSP(e.agora) }];\n}\n\n// ═══ entrada deste nó ═══\n// Disparo manual é SEMPRE dry-run: lê tudo, monta as linhas, não grava nem avisa no Slack.\n// ⚠ $execution.mode vale 'test' ou 'production' — nunca 'manual'.\nreturn fase0Modo({ agora: new Date(), escrever: $execution.mode === 'production' }).map((json) => ({ json }));\n" } },
  output: [{ escrever: false, data_foto: "2026-11-30" }],
});

const lwGrupos = node({
  type: 'n8n-nodes-base.httpRequest', version: 4.2,
  config: { name: "LW · grupos de turma", position: [240, 100], executeOnce: true,
    parameters: { method: 'GET', url: 'https://aulas.mevbrasil.com.br/admin/api/v2/user_groups', authentication: 'genericCredentialType', genericAuthType: 'httpCustomAuth',
      options: { pagination: { pagination: { parameters: { parameters: [{ name: 'page', value: '={{ $pageCount + 1 }}' }] }, paginationCompleteWhen: 'other', completeExpression: '={{ $response.statusCode !== 200 || !$response.body.meta || $response.body.meta.page >= $response.body.meta.totalPages }}', limitPagesFetched: true, maxRequests: 50, requestInterval: 350 } }, response: { response: { fullResponse: true, neverError: true } } } },
    credentials: { httpCustomAuth: { id: 'L47KkpGA7ckY5GvN', name: 'LW · acesso MevClinic' } } },
  output: [{ statusCode: 200, body: {} }],
});

const cursos = node({
  type: 'n8n-nodes-base.code', version: 2,
  config: { name: "1 · Cursos das turmas", position: [460, 100],
    parameters: { mode: 'runOnceForAllItems', language: 'javaScript', jsCode: "// GERADO de src/n8n/progresso-lw/progresso-lw.js por build.py.\n// NÃO EDITE AQUI: edite a fonte, rode roda-teste.py e regere.\nconst CONFIG = {\n  TAG_GRUPO: \"mevclinic\",\n  RE_TURMA: /^\\s*NCL\\s*(\\d{2,3})\\s*$/i,          // \"NCL 69\", \"NCL68\"; \"NCL 27-01-26\" fica de fora\n  RE_CURSO_TURMA: /^trilha-fundamental-ncl\\d+$/,   // formato antigo: um curso por turma\n  RE_CURSO_MENTORIAS: /^mentorias-trilha-fundamental-/,\n  RE_CURSO_TEORIA: /^trilha-fundamental-mevclinic/,\n  RE_GRAVACAO: /^\\s*grava[çc][ãa]o\\b/i,\n  PRAZO_GRAVACAO_DIAS: 1,   // padrão: a gravação sobe no mesmo dia da mentoria ou no seguinte\n};\nfunction corpoDe(r) { return r && r.body !== undefined ? r.body : r; }\nfunction statusDe(r) { return r && r.statusCode !== undefined ? Number(r.statusCode) : 200; }\nfunction fase1Cursos(e) {\n  const erros = [], avisos = [];\n  const porTurma = {};\n  for (const pg of e.paginasGrupos || []) {\n    if (statusDe(pg) !== 200) { erros.push(`LW: grupos de usuários HTTP ${statusDe(pg)}`); continue; }\n    for (const g of (corpoDe(pg) || {}).data || []) {\n      const tags = (g.tags || []).map((t) => String(t).toLowerCase());\n      if (tags.indexOf(CONFIG.TAG_GRUPO) < 0) continue;\n      const m = String(g.title || \"\").match(CONFIG.RE_TURMA);\n      if (!m) continue;\n      const turma = \"NCL\" + m[1];\n      const cursos = ((g.products || {}).courses) || [];\n      const proprio = cursos.filter((c) => CONFIG.RE_CURSO_TURMA.test(c) || CONFIG.RE_CURSO_MENTORIAS.test(c));\n      if (!proprio.length) continue;\n      if (proprio.length > 1) avisos.push(`${turma}: mais de um curso da turma (${proprio.join(\", \")}); usei o primeiro`);\n      if (porTurma[turma]) { avisos.push(`${turma}: dois grupos com o mesmo número; usei o primeiro`); continue; }\n      const curso = proprio[0];\n      const formato = CONFIG.RE_CURSO_MENTORIAS.test(curso) ? \"mentorias\" : \"trilha_turma\";\n      const teoria = formato === \"mentorias\" ? (cursos.find((c) => CONFIG.RE_CURSO_TEORIA.test(c)) || null) : null;\n      if (formato === \"mentorias\" && !teoria) avisos.push(`${turma}: curso de mentorias sem curso de teoria no grupo`);\n      porTurma[turma] = { turma, curso_id: curso, formato, curso_teoria: teoria };\n    }\n  }\n  const itens = Object.keys(porTurma).sort().map((t) => porTurma[t]);\n  if (!itens.length) erros.push(\"nenhuma turma com curso próprio encontrada nos grupos da LW\");\n  return { itens, erros, avisos };\n}\n\n// ═══ entrada deste nó ═══\nconst g = (n) => $(n).all().map((i) => i.json);\n\nconst r = fase1Cursos({ paginasGrupos: g('LW · grupos de turma') });\nconst itens = r.itens.length ? r.itens : [{ sentinela: true, curso_id: 'sentinela-invalido', turma: '' }];\n// o pacote (erros e avisos) vai no primeiro item\nreturn itens.map((json, i) => ({ json: i === 0 ? Object.assign({}, json, { pacote: { erros: r.erros, avisos: r.avisos } }) : json }));\n" } },
  output: [{ turma: "NCL69", curso_id: "mentorias-trilha-fundamental-mevclinic-40-turma-69", formato: "mentorias", curso_teoria: "trilha-fundamental-mevclinic4" }],
});

const lwMatriculados = node({
  type: 'n8n-nodes-base.httpRequest', version: 4.2,
  config: { name: "LW · matriculados no curso", position: [680, 100],
    parameters: { method: 'GET', url: expr('https://aulas.mevbrasil.com.br/admin/api/v2/courses/{{ $json.curso_id }}/users'), authentication: 'genericCredentialType', genericAuthType: 'httpCustomAuth',
      options: { pagination: { pagination: { parameters: { parameters: [{ name: 'page', value: '={{ $pageCount + 1 }}' }] }, paginationCompleteWhen: 'other', completeExpression: '={{ $response.statusCode !== 200 || !$response.body.meta || $response.body.meta.page >= $response.body.meta.totalPages }}', limitPagesFetched: true, maxRequests: 50, requestInterval: 350 } }, response: { response: { fullResponse: true, neverError: true } } } },
    credentials: { httpCustomAuth: { id: 'L47KkpGA7ckY5GvN', name: 'LW · acesso MevClinic' } } },
  output: [{ statusCode: 200, body: {} }],
});

const pares = node({
  type: 'n8n-nodes-base.code', version: 2,
  config: { name: "2 · Pares aluno × curso", position: [900, 100],
    parameters: { mode: 'runOnceForAllItems', language: 'javaScript', jsCode: "// GERADO de src/n8n/progresso-lw/progresso-lw.js por build.py.\n// NÃO EDITE AQUI: edite a fonte, rode roda-teste.py e regere.\nfunction corpoDe(r) { return r && r.body !== undefined ? r.body : r; }\nfunction statusDe(r) { return r && r.statusCode !== undefined ? Number(r.statusCode) : 200; }\nfunction fase2Pares(e) {\n  const erros = [];\n  const cursos = {};\n  for (const c of e.cursos || []) cursos[c.curso_id] = c;\n  const vistos = {};\n  const pares = [];\n  for (const pg of e.paginasMatriculados || []) {\n    const c = cursos[pg.curso_id];\n    if (!c) continue;\n    if (statusDe(pg) !== 200) { erros.push(`LW: matriculados de \\`${pg.curso_id}\\` HTTP ${statusDe(pg)}`); continue; }\n    for (const u of (corpoDe(pg) || {}).data || []) {\n      if (!u || !u.id || u.is_admin || u.is_instructor || u.is_suspended) continue;\n      const alvos = [{ curso_id: c.curso_id, papel: c.formato }];\n      if (c.curso_teoria) alvos.push({ curso_id: c.curso_teoria, papel: \"teoria\" });\n      for (const a of alvos) {\n        const k = u.id + \"|\" + a.curso_id;\n        if (vistos[k]) continue;\n        vistos[k] = true;\n        pares.push({ lw_user_id: u.id, turma: c.turma, curso_id: a.curso_id, papel: a.papel });\n      }\n    }\n  }\n  return { pares, erros };\n}\n\n// ═══ entrada deste nó ═══\nconst g = (n) => $(n).all().map((i) => i.json);\nfunction comPedido(noHttp, noPedido) {\n  const pedidos = g(noPedido);\n  return $(noHttp).all().map((it) => {\n    const pi = Array.isArray(it.pairedItem) ? it.pairedItem[0] : it.pairedItem;\n    const p = pedidos[pi && pi.item != null ? pi.item : 0] || {};\n    return Object.assign({}, p, it.json);\n  });\n}\n\nconst cursosItens = g('1 · Cursos das turmas').filter((c) => !c.sentinela);\nconst r = fase2Pares({ cursos: cursosItens, paginasMatriculados: comPedido('LW · matriculados no curso', '1 · Cursos das turmas') });\nconst itens = r.pares.length ? r.pares : [{ sentinela: true, lw_user_id: '000000000000000000000000', curso_id: 'sentinela-invalido' }];\nreturn itens.map((json, i) => ({ json: i === 0 ? Object.assign({}, json, { pacote: { erros: r.erros } }) : json }));\n" } },
  output: [{ lw_user_id: "6a0000000000000000000000", turma: "NCL69", curso_id: "trilha-fundamental-mevclinic4", papel: "teoria" }],
});

const lwProgresso = node({
  type: 'n8n-nodes-base.httpRequest', version: 4.2,
  config: { name: "LW · progresso do aluno", position: [1120, 100],
    parameters: { method: 'GET', url: expr('https://aulas.mevbrasil.com.br/admin/api/v2/users/{{ $json.lw_user_id }}/courses/{{ $json.curso_id }}/progress'), authentication: 'genericCredentialType', genericAuthType: 'httpCustomAuth',
      options: { batching: { batch: { batchSize: 1, batchInterval: 350 } }, response: { response: { fullResponse: true, neverError: true } } } },
    credentials: { httpCustomAuth: { id: 'L47KkpGA7ckY5GvN', name: 'LW · acesso MevClinic' } } },
  output: [{ statusCode: 200, body: {} }],
});

const linhas = node({
  type: 'n8n-nodes-base.code', version: 2,
  config: { name: "3 · Linhas da foto", position: [1340, 100],
    parameters: { mode: 'runOnceForAllItems', language: 'javaScript', jsCode: "// GERADO de src/n8n/progresso-lw/progresso-lw.js por build.py.\n// NÃO EDITE AQUI: edite a fonte, rode roda-teste.py e regere.\nconst CONFIG = {\n  TAG_GRUPO: \"mevclinic\",\n  RE_TURMA: /^\\s*NCL\\s*(\\d{2,3})\\s*$/i,          // \"NCL 69\", \"NCL68\"; \"NCL 27-01-26\" fica de fora\n  RE_CURSO_TURMA: /^trilha-fundamental-ncl\\d+$/,   // formato antigo: um curso por turma\n  RE_CURSO_MENTORIAS: /^mentorias-trilha-fundamental-/,\n  RE_CURSO_TEORIA: /^trilha-fundamental-mevclinic/,\n  RE_GRAVACAO: /^\\s*grava[çc][ãa]o\\b/i,\n  PRAZO_GRAVACAO_DIAS: 1,   // padrão: a gravação sobe no mesmo dia da mentoria ou no seguinte\n};\nfunction corpoDe(r) { return r && r.body !== undefined ? r.body : r; }\nfunction statusDe(r) { return r && r.statusCode !== undefined ? Number(r.statusCode) : 200; }\nfunction moduloDe(secao) {\n  const s = String(secao || \"\");\n  const m = s.match(/^\\s*(?:m[óo]dulo|passo)\\s+(\\d+)/i);\n  if (m) return Number(m[1]);\n  if (/\\(abertura\\)/i.test(s)) return 0;\n  return null;\n}\nfunction ehGravacao(titulo, tipo) {\n  return /video/i.test(String(tipo || \"\")) && CONFIG.RE_GRAVACAO.test(String(titulo || \"\"));\n}\nfunction fase3Linhas(e) {\n  const linhas = [], erros = [];\n  let semResposta = 0;\n  for (const r of e.respostas || []) {\n    if (!r.lw_user_id) continue;\n    if (statusDe(r) !== 200) {\n      semResposta++;\n      if (erros.length < 5) erros.push(`LW: progresso de ${r.lw_user_id} em \\`${r.curso_id}\\` HTTP ${statusDe(r)}`);\n      continue;\n    }\n    for (const s of (corpoDe(r) || {}).progress_per_section_unit || []) {\n      for (const u of s.units || []) {\n        const secao = String(u.unit_section_name || \"\").trim();\n        linhas.push({\n          data_foto: e.data_foto,\n          lw_user_id: r.lw_user_id,\n          turma: r.turma,\n          curso_id: r.curso_id,\n          papel: r.papel,\n          secao,\n          modulo_n: moduloDe(secao),\n          unidade_id: u.unit_id,\n          unidade_titulo: String(u.unit_name || \"\").trim(),\n          unidade_tipo: u.unit_type || \"\",\n          eh_gravacao: ehGravacao(u.unit_name, u.unit_type),\n          status: u.unit_status || \"\",\n          percentual: Number(u.unit_progress_rate || 0),\n          tempo_s: Number(u.time_on_unit || 0),\n          duracao_s: Number(u.unit_duration || 0),\n        });\n      }\n    }\n  }\n  if (semResposta > 5) erros.push(`… e mais ${semResposta - 5} respostas de progresso com erro`);\n  return { linhas, erros, semResposta };\n}\nfunction resumoSecoes(linhas) {\n  const s = {};\n  for (const l of linhas || []) {\n    if (!l || l.modulo_n == null || !/video/i.test(String(l.unidade_tipo || \"\"))) continue;\n    const k = l.turma + \"|\" + l.modulo_n;\n    const x = s[k] || (s[k] = { gravacoes: {}, semPrefixo: {} });\n    if (l.eh_gravacao) x.gravacoes[l.unidade_id] = true;\n    else if (CONFIG.RE_CURSO_MENTORIAS.test(String(l.curso_id || \"\"))) x.semPrefixo[l.unidade_id] = true;\n  }\n  const out = {};\n  for (const k of Object.keys(s)) {\n    out[k] = { gravacoes: Object.keys(s[k].gravacoes).length, semPrefixo: Object.keys(s[k].semPrefixo).length };\n  }\n  return out;\n}\n\n// ═══ entrada deste nó ═══\nconst g = (n) => $(n).all().map((i) => i.json);\nfunction comPedido(noHttp, noPedido) {\n  const pedidos = g(noPedido);\n  return $(noHttp).all().map((it) => {\n    const pi = Array.isArray(it.pairedItem) ? it.pairedItem[0] : it.pairedItem;\n    const p = pedidos[pi && pi.item != null ? pi.item : 0] || {};\n    return Object.assign({}, p, it.json);\n  });\n}\n\nconst modo = $('⚙️ Modo').first().json;\nconst respostas = comPedido('LW · progresso do aluno', '2 · Pares aluno × curso').filter((r) => !r.sentinela);\nconst r = fase3Linhas({ data_foto: modo.data_foto, respostas });\nconst pacote = {\n  data_foto: modo.data_foto, escrever: modo.escrever, linhas: r.linhas.length,\n  pares: respostas.length, gravacoes: r.linhas.filter((l) => l.eh_gravacao).length,\n  turmas: Array.from(new Set(r.linhas.map((l) => l.turma))).sort(),\n  erros: [].concat(($('1 · Cursos das turmas').first().json.pacote || {}).erros || [],\n                   ($('2 · Pares aluno × curso').first().json.pacote || {}).erros || [], r.erros),\n  avisos: ($('1 · Cursos das turmas').first().json.pacote || {}).avisos || [],\n  secoes: resumoSecoes(r.linhas),\n};\nconst itens = r.linhas.length ? r.linhas : [{ vazio: true }];\nreturn itens.map((json, i) => ({ json: i === 0 ? Object.assign({}, json, { pacote }) : json }));\n" } },
  output: [{ data_foto: "2026-11-30", lw_user_id: "6a0000000000000000000000", turma: "NCL67", curso_id: "trilha-fundamental-ncl67", papel: "trilha_turma", secao: "Módulo 2", modulo_n: 2, unidade_id: "u", unidade_titulo: "Gravação Mentoria - Avaliar", unidade_tipo: "video", eh_gravacao: true, status: "not_completed", percentual: 85, tempo_s: 60, duracao_s: 100 }],
});

const escreve = ifElse({
  version: 2.2,
  config: { name: 'Grava?', position: [1560, 100],
    parameters: { conditions: { options: { caseSensitive: true, leftValue: '', typeValidation: 'loose', version: 2 },
      conditions: [{ leftValue: expr("{{ $('⚙️ Modo').first().json.escrever }}"), operator: { type: 'boolean', operation: 'true', singleValue: true } },
                   { leftValue: expr('{{ $json.unidade_id }}'), rightValue: '', operator: { type: 'string', operation: 'notEmpty', singleValue: true } }], combinator: 'and' } } },
});

const lotes = node({
  type: 'n8n-nodes-base.code', version: 2,
  config: { name: "Lotes para o Supabase", position: [1780, 0],
    parameters: { mode: 'runOnceForAllItems', language: 'javaScript', jsCode: "// GERADO de src/n8n/progresso-lw/progresso-lw.js por build.py.\n// NÃO EDITE AQUI: edite a fonte, rode roda-teste.py e regere.\nfunction faseLotes(e) {\n  const tam = e.tamanho || 500;\n  const linhas = (e.linhas || []).filter((l) => l && l.unidade_id).map((l) => ({\n    data_foto: l.data_foto, user_id: l.lw_user_id, turma: l.turma, curso_id: l.curso_id, papel: l.papel,\n    secao: l.secao, modulo_n: l.modulo_n, unidade_id: l.unidade_id, unidade_titulo: l.unidade_titulo,\n    unidade_tipo: l.unidade_tipo, eh_gravacao: l.eh_gravacao, status: l.status, percentual: l.percentual,\n    tempo_s: l.tempo_s, duracao_s: l.duracao_s,\n  }));\n  const lotes = [];\n  for (let i = 0; i < linhas.length; i += tam) lotes.push({ linhas: linhas.slice(i, i + tam) });\n  return lotes;\n}\n\n// ═══ entrada deste nó ═══\n// só chegam aqui as linhas de uma rodada agendada (Grava? = sim)\nreturn faseLotes({ linhas: $input.all().map((i) => i.json), tamanho: 500 }).map((json) => ({ json }));\n" } },
  output: [{ linhas: [] }],
});

const grava = node({
  type: 'n8n-nodes-base.httpRequest', version: 4.2,
  config: { name: 'Supabase · grava a foto (upsert)', position: [2000, 0],
    parameters: { method: 'POST', url: 'https://SEU_PROJETO.supabase.co/rest/v1/lw_progresso_aula',
      authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',
      sendQuery: true, queryParameters: { parameters: [{ name: 'on_conflict', value: 'user_id,curso_id,unidade_id' }] },
      sendHeaders: true, headerParameters: { parameters: [{ name: 'Prefer', value: 'resolution=merge-duplicates,return=minimal' }] },
      sendBody: true, specifyBody: 'json', jsonBody: expr('{{ JSON.stringify($json.linhas) }}'),
      options: { batching: { batch: { batchSize: 1, batchInterval: 200 } } } },
    credentials: { supabaseApi: { id: 'LJAkm3MCiesYURQY', name: 'Supabase account' } } },
  output: [{}],
});

const decideApagar = node({
  type: 'n8n-nodes-base.code', version: 2,
  config: { name: "5 · Apaga a foto anterior?", position: [2220, 0], executeOnce: true,
    parameters: { mode: 'runOnceForAllItems', language: 'javaScript', jsCode: "// GERADO de src/n8n/progresso-lw/progresso-lw.js por build.py.\n// NÃO EDITE AQUI: edite a fonte, rode roda-teste.py e regere.\nfunction podeApagar(e) {\n  return e.escrever === true && (e.linhas || 0) > 0 && !(e.erros || []).length;\n}\n\n// ═══ entrada deste nó ═══\n// se qualquer lote falhou, o n8n já parou antes daqui (e o alerta de erro sai)\nconst pacote = $('3 · Linhas da foto').first().json.pacote || {};\nreturn [{ json: { apagar: podeApagar(pacote), data_foto: pacote.data_foto } }];\n" } },
  output: [{ apagar: true, data_foto: "2026-12-02" }],
});

const seApaga = ifElse({
  version: 2.2,
  config: { name: 'Apaga?', position: [2440, 0],
    parameters: { conditions: { options: { caseSensitive: true, leftValue: '', typeValidation: 'strict', version: 2 },
      conditions: [{ leftValue: expr('{{ $json.apagar }}'), operator: { type: 'boolean', operation: 'true', singleValue: true } }], combinator: 'and' } } },
});
const apaga = node({
  type: 'n8n-nodes-base.httpRequest', version: 4.2,
  config: { name: 'Supabase · apaga fotos antigas', position: [2660, -100], executeOnce: true,
    parameters: { method: 'DELETE', url: 'https://SEU_PROJETO.supabase.co/rest/v1/lw_progresso_aula',
      authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',
      sendQuery: true, queryParameters: { parameters: [{ name: 'data_foto', value: expr('lt.{{ $json.data_foto }}') }] },
      sendHeaders: true, headerParameters: { parameters: [{ name: 'Prefer', value: 'return=minimal' }] },
      options: {} },
    credentials: { supabaseApi: { id: 'LJAkm3MCiesYURQY', name: 'Supabase account' } } },
  output: [{}],
});

const mentorias = node({
  type: 'n8n-nodes-base.httpRequest', version: 4.2,
  config: { name: 'Supabase · mentorias dos últimos 30 dias', position: [2880, 100], executeOnce: true,
    parameters: { method: 'GET', url: 'https://SEU_PROJETO.supabase.co/rest/v1/presencas_mentoria',
      authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',
      sendQuery: true, queryParameters: { parameters: [
        { name: 'select', value: 'turma,modulo_n,mentoria_data,tema' },
        { name: 'mentoria_data', value: expr('gte.{{ $now.minus({ days: 30 }).toISODate() }}') }] },
      options: { response: { response: { fullResponse: true, neverError: true } } } },
    credentials: { supabaseApi: { id: 'LJAkm3MCiesYURQY', name: 'Supabase account' } } },
  output: [{ statusCode: 200, body: [] }],
});

const fecha = node({
  type: 'n8n-nodes-base.code', version: 2,
  config: { name: "4 · Fecha a rodada", position: [3100, 100], executeOnce: true,
    parameters: { mode: 'runOnceForAllItems', language: 'javaScript', jsCode: "// GERADO de src/n8n/progresso-lw/progresso-lw.js por build.py.\n// NÃO EDITE AQUI: edite a fonte, rode roda-teste.py e regere.\nconst CONFIG = {\n  TAG_GRUPO: \"mevclinic\",\n  RE_TURMA: /^\\s*NCL\\s*(\\d{2,3})\\s*$/i,          // \"NCL 69\", \"NCL68\"; \"NCL 27-01-26\" fica de fora\n  RE_CURSO_TURMA: /^trilha-fundamental-ncl\\d+$/,   // formato antigo: um curso por turma\n  RE_CURSO_MENTORIAS: /^mentorias-trilha-fundamental-/,\n  RE_CURSO_TEORIA: /^trilha-fundamental-mevclinic/,\n  RE_GRAVACAO: /^\\s*grava[çc][ãa]o\\b/i,\n  PRAZO_GRAVACAO_DIAS: 1,   // padrão: a gravação sobe no mesmo dia da mentoria ou no seguinte\n};\nfunction faseGravacoes(e) {\n  const prazo = e.prazoDias == null ? CONFIG.PRAZO_GRAVACAO_DIAS : e.prazoDias;\n  const hoje = Date.parse(e.data_foto + \"T00:00:00Z\");\n  const turmas = {};\n  for (const t of e.turmas || []) turmas[t] = true;\n  const vistas = {};\n  const ms = [];\n  for (const m of e.mentorias || []) {\n    if (!m || !m.turma || !m.mentoria_data || m.modulo_n == null || !turmas[m.turma]) continue;\n    const k = m.turma + \"|\" + m.modulo_n + \"|\" + m.mentoria_data;\n    if (vistas[k]) continue;\n    vistas[k] = true;\n    ms.push(m);\n  }\n  ms.sort((a, b) => (a.turma + a.mentoria_data < b.turma + b.mentoria_data ? -1 : 1));\n  const avisos = [];\n  for (const m of ms) {\n    const dias = Math.round((hoje - Date.parse(String(m.mentoria_data).slice(0, 10) + \"T00:00:00Z\")) / 86400000);\n    if (!(dias > prazo)) continue;\n    const s = (e.secoes || {})[m.turma + \"|\" + m.modulo_n] || { gravacoes: 0, semPrefixo: 0 };\n    if (s.gravacoes > 0) continue;\n    const d = String(m.mentoria_data);\n    const quando = d.slice(8, 10) + \"/\" + d.slice(5, 7);\n    const dica = s.semPrefixo\n      ? ` — a seção tem ${s.semPrefixo} vídeo sem \"Gravação\" no começo do título: é só renomear`\n      : \"\";\n    avisos.push(`🎥 ${m.turma} · ${m.tema || \"mentoria \" + m.modulo_n} (${quando}): sem gravação na LW há ${dias} dias${dica}`);\n  }\n  return avisos;\n}\nfunction fase4Fecha(e) {\n  const erros = [].concat(e.erros || []);\n  const avisos = [].concat(e.avisos || []);\n  const n = e.linhas || 0;\n  if (!n) erros.push(\"a rodada não produziu nenhuma linha de progresso\");\n  if (e.escrever && erros.length) avisos.push(\"a foto anterior ficou no Supabase por causa dos erros acima\");\n  const turmas = (e.turmas || []).join(\", \");\n  const resumo = `${n} linhas · ${e.pares || 0} pares aluno × curso · turmas: ${turmas || \"nenhuma\"} · gravações: ${e.gravacoes || 0}`;\n  const textoAlerta = erros.length || avisos.length\n    ? `:warning: *Progresso LW* (${e.data_foto}${e.escrever ? \"\" : \", dry-run\"}): ${resumo}\\n` +\n      erros.map((x) => \"• \" + x).join(\"\\n\") + (erros.length && avisos.length ? \"\\n\" : \"\") +\n      avisos.map((x) => \"• ℹ️ \" + x).join(\"\\n\")\n    : \"\";\n  return [{ resumo, textoAlerta, apagaAntesDe: e.data_foto, escrever: e.escrever === true }];\n}\n\n// ═══ entrada deste nó ═══\n// mentoria que passou do prazo sem gravação na LW entra como aviso (padrão: sobe até o dia seguinte)\nconst pacote = $('3 · Linhas da foto').first().json.pacote || {};\nconst resp = $('Supabase · mentorias dos últimos 30 dias').first().json;\nconst avisosGravacao = resp.statusCode === 200 && Array.isArray(resp.body)\n  ? faseGravacoes({ data_foto: pacote.data_foto, turmas: pacote.turmas, secoes: pacote.secoes, mentorias: resp.body })\n  : [`não consegui ler as mentorias no Supabase (HTTP ${resp.statusCode}); a checagem de gravação não rodou`];\nreturn fase4Fecha(Object.assign({}, pacote, { avisos: [].concat(pacote.avisos || [], avisosGravacao) })).map((json) => ({ json }));\n" } },
  output: [{ resumo: "x", textoAlerta: "", escrever: false }],
});

const temAlerta = ifElse({
  version: 2.2,
  config: { name: 'Tem alerta?', position: [3320, 100],
    parameters: { conditions: { options: { caseSensitive: true, leftValue: '', typeValidation: 'strict', version: 2 },
      conditions: [{ leftValue: expr('{{ $json.textoAlerta }}'), rightValue: '', operator: { type: 'string', operation: 'notEmpty', singleValue: true } },
                   { leftValue: expr('{{ $json.escrever }}'), operator: { type: 'boolean', operation: 'true', singleValue: true } }], combinator: 'and' } } },
});
const slackAlerta = node({
  type: 'n8n-nodes-base.slack', version: 2.3,
  config: { name: 'Alerta em #alertas-automação', position: [3540, 100],
    parameters: { resource: 'message', operation: 'post', select: 'channel',
      channelId: { __rl: true, mode: 'id', value: 'SEU_CANAL_SLACK' }, messageType: 'text', text: expr('{{ $json.textoAlerta }}'),
      otherOptions: { includeLinkToWorkflow: false } },
    credentials: { slackApi: { id: 'JAxFkTT7SzgxIAWw', name: 'Slack · avisos MevClinic' } } },
  output: [{ ok: true }],
});
const seFalhar = trigger({
  type: 'n8n-nodes-base.errorTrigger', version: 1,
  config: { name: 'Se algo quebrar', position: [2880, 400] },
  output: [{ execution: { lastNodeExecuted: 'x', error: { message: 'y' } } }],
});

const msgErro = node({
  type: 'n8n-nodes-base.code', version: 2,
  config: { name: "Mensagem de erro", position: [3100, 400],
    parameters: { mode: 'runOnceForAllItems', language: 'javaScript', jsCode: "// GERADO de src/n8n/progresso-lw/progresso-lw.js por build.py.\n// NÃO EDITE AQUI: edite a fonte, rode roda-teste.py e regere.\nfunction faseErro(e) {\n  const x = e.erro || {};\n  const ex = x.execution || {};\n  const nome = ex.lastNodeExecuted || \"?\";\n  const msg = ((ex.error || {}).message) || \"sem mensagem\";\n  return [{ textoAlerta: `:rotating_light: *Progresso LW* quebrou no nó \\`${nome}\\`: ${msg}` }];\n}\n\n// ═══ entrada deste nó ═══\nreturn faseErro({ erro: $input.first().json }).map((json) => ({ json }));\n" } },
  output: [{ textoAlerta: "x" }],
});

const nota = sticky('## Progresso LW → Supabase (diário)\n' +
  'Todo dia às 4h30, antes da carga e da geração dos rascunhos. Lê os grupos de turma da LW (tag mevclinic), acha o curso de cada turma, ' +
  'lista os matriculados e puxa o progresso por aula. Grava (upsert) uma linha por aluno × aula em `public.lw_progresso_aula` no Supabase. ' +
  'Só apaga a foto anterior se a de hoje veio inteira, sem nenhum erro.\n\n' +
  '**Disparo manual = dry-run.** Só a execução agendada grava e avisa no Slack.\n\n' +
  'Gravação = vídeo com título começando por "Gravação", na seção da mentoria. Assistida = `status` completed (o percentual sobe pulando o vídeo). ' +
  'Mentoria sem gravação depois do dia seguinte vira aviso em #alertas-automação.\n\n' +
  'Quem usa: a falta compensada do Felipe (`atualizar_presencas`, flag `falta_compensada_ativa`).\n\n' +
  'Lógica: `src/n8n/progresso-lw/progresso-lw.js`. Não edite os nós Code aqui; edite a fonte, teste e regere.', [modo], { color: 4, position: [-240, -380], width: 620, height: 360 });

export default workflow('progresso-lw', 'Progresso LW → Supabase (diário)')
  .add(gatilhoDiario).to(modo)
  .add(gatilhoManual).to(modo)
  .add(modo).to(lwGrupos).to(cursos).to(lwMatriculados).to(pares).to(lwProgresso).to(linhas)
  .to(escreve.onTrue(lotes.to(grava).to(decideApagar).to(seApaga.onTrue(apaga.to(mentorias)).onFalse(mentorias))).onFalse(mentorias))
  .add(mentorias).to(fecha).to(temAlerta.onTrue(slackAlerta))
  .add(seFalhar).to(msgErro).to(slackAlerta)
  .add(nota);
