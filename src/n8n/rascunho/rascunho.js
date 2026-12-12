// Rascunho de WhatsApp com IA → public.rascunhos (n8n). Orquestra as quatro camadas:
//   1. planejador.js: fatos do aluno (tabelas do Supabase) → plano da mensagem, com as regras de regras.js
//   2. escritor: o modelo (provedores.js) recebe o prompt de voz e o plano; só escreve
//   3. guardrails.js: conferem o texto contra regras fixas e contra o plano
//   4. resultado: pronto, nova tentativa com o que falhou (no ciclo seguinte, 5 min) ou reprovado
//
// A cada 5 minutos (5h50–22h): cria pedidos para tickets abertos sem rascunho, pega até 10, monta o plano,
// gera, confere e grava. Disparo manual = dry-run com um caso do eval: não cria nem grava pedido.
//
// Os nós Code do n8n são GERADOS de regras.js, planejador.js, guardrails.js, provedores.js e deste arquivo
// por build.py. Não edite no n8n: edite aqui, rode roda-teste.py e regere.
//
// Nenhum dado pessoal vai ao modelo: o plano usa [Nome] e [Líder] e não leva valores do formulário de negócio.
const CONFIG = {
  MODELO: { id: "gpt-6-luna", esforco: "high", max_tokens: 8000, preco: { entrada: 0.10, saida: 0.50 } },   // US$/milhão (25/11/2026)
  PROMPT_VERSAO: "voz_v4",
};
function versaoGeracao() {
  return CONFIG.PROMPT_VERSAO + "+" + REGRAS.VERSAO;
}

// Tentativa anterior reprovada (pegar_pedidos_rascunho devolve a linha com o texto e as checagens da última vez).
// Resposta do nó HTTP com fullResponse: { statusCode, body }.
function corpoDe(r) { return r && r.body !== undefined ? r.body : r; }
function statusDe(r) { return r && r.statusCode !== undefined ? Number(r.statusCode) : 200; }
function anteriorDe(pedido) {
  const p = pedido || {};
  const bloq = (p.checagens || []).filter((c) => typeof c === "string" && c.indexOf("ressalva: ") !== 0);
  return p.texto && bloq.length ? { texto: p.texto, problemas: bloq } : null;
}

// ── Resultado de cada pedido ───────────────────────────────────────────────────
// Uma geração por ciclo. Bloqueado nos guardrails volta a 'pendente' e é gerado de novo no ciclo seguinte (5 min),
// agora com o texto anterior e o que corrigir; na última tentativa (REGRAS.TENTATIVAS) fica 'reprovado'.
// Ressalvas não bloqueiam: vão para checagens com o prefixo "ressalva: ". Erro de API vira 'erro'.
// e: { pedido (tentativas já somada), entrada, erroEntrada, modelo: leProvedor(), problemas: guardrails(), agora }
function resultado(e) {
  const p = e.pedido || {};
  const m = e.modelo || {};
  const custo = Number(p.custo_usd || 0) + Number(m.custo_usd || 0);
  const base = {
    entrada: e.entrada || null, prompt_versao: versaoGeracao(), modelo: CONFIG.MODELO.id,
    custo_usd: Math.round(custo * 1e6) / 1e6, latencia_ms: m.latencia_ms || null,
  };
  if (e.erroEntrada) return Object.assign(base, { status: "erro", texto: null, checagens: null, erro: e.erroEntrada });
  if (!m.texto) return Object.assign(base, { status: "erro", texto: null, checagens: null, erro: m.erro || "sem resposta do modelo" });
  if (!Array.isArray(e.problemas)) return Object.assign(base, { status: "erro", texto: m.texto, checagens: null, erro: "guardrails não rodaram" });
  const bloq = bloqueios(e.problemas).map((x) => x.detalhe);
  const ress = e.problemas.filter((x) => x.gravidade === "ressalva").map((x) => "ressalva: " + x.detalhe);
  if (!bloq.length) return Object.assign(base, { status: "pronto", texto: m.texto, checagens: ress, erro: null, gerado_em: e.agora });
  const ultima = Number(p.tentativas || 1) >= REGRAS.TENTATIVAS;
  return Object.assign(base, { status: ultima ? "reprovado" : "pendente", texto: m.texto, checagens: bloq.concat(ress), erro: null,
    gerado_em: ultima ? e.agora : null });
}

function resumoRodada(e) {
  const rs = e.resultados || [];
  const n = (s) => rs.filter((r) => r.status === s).length;
  const resumo = `${rs.length} pedidos · ${n("pronto")} prontos · ${n("pendente")} para gerar de novo · ${n("reprovado")} reprovados · ${n("erro")} com erro`;
  const erros = rs.filter((r) => r.status === "erro").map((r) => `pedido ${r.id}: ${r.erro}`);
  const linhas = rs.map((r) => `${r.id} → ${r.status}${r.checagens && r.checagens.length ? " (" + r.checagens.join("; ") + ")" : ""}`);
  const textoAlerta = erros.length
    ? `:warning: *Rascunho IA*${e.escrever ? "" : " (dry-run)"}: ${resumo}\n` + erros.slice(0, 5).map((x) => "• " + x).join("\n")
    : "";
  return { resumo, linhas, textoAlerta, escrever: e.escrever === true };
}

if (typeof module !== "undefined") {
  module.exports = {
    corpoDe, statusDe,
    CONFIG, REGRAS, versaoGeracao, anteriorDe, resultado, resumoRodada, planejar, entradaEscritor, fatosDeTabelas,
    guardrails, bloqueios, corpoProvedor, leProvedor,
  };
}
