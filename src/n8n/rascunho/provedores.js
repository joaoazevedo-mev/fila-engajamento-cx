// Adaptadores de fornecedor: o resto do código só conhece { sistema, entrada } → { texto, custo_usd, latencia_ms, erro }.
// Trocar de modelo = trocar MODELO em CONFIG (rascunho.js) e rodar o eval. O fornecedor sai do nome do modelo.
const PROVEDORES = {
  openai: {
    url: "https://api.openai.com/v1/chat/completions",
    corpo: (m, e) => Object.assign(
      { model: m.id, max_completion_tokens: m.max_tokens, messages: [{ role: "system", content: e.sistema }, { role: "user", content: e.entrada }] },
      m.esforco ? { reasoning_effort: m.esforco } : {}),
    le: (b) => {
      const ch = (b.choices || [])[0] || {};
      const u = b.usage || {};
      return { texto: String(((ch.message || {}).content) || "").trim(), parada: ch.finish_reason,
        tok_e: Number(u.prompt_tokens || 0), tok_s: Number(u.completion_tokens || 0) };
    },
    latencia: (h) => Number(h["openai-processing-ms"] || h["Openai-Processing-Ms"] || 0) || null,
  },
  anthropic: {
    url: "https://api.anthropic.com/v1/messages",
    corpo: (m, e) => Object.assign(
      { model: m.id, max_tokens: m.max_tokens, system: e.sistema, messages: [{ role: "user", content: e.entrada }] },
      m.esforco ? { output_config: { effort: m.esforco } } : {}),
    le: (b) => {
      const u = b.usage || {};
      return { texto: (b.content || []).filter((c) => c.type === "text").map((c) => c.text).join("").trim(),
        parada: b.stop_reason, tok_e: Number(u.input_tokens || 0), tok_s: Number(u.output_tokens || 0) };
    },
    latencia: () => null,
  },
};
function provedorDe(modeloId) {
  return /^claude-/.test(String(modeloId)) ? "anthropic" : "openai";
}
// m: { id, esforco, max_tokens, preco: { entrada, saida } }   e: { sistema, entrada }
function corpoProvedor(m, e) {
  return PROVEDORES[provedorDe(m.id)].corpo(m, e);
}
function leProvedor(m, r) {
  const prov = provedorDe(m.id);
  const st = r && r.statusCode !== undefined ? Number(r.statusCode) : 200;
  const b = (r && r.body !== undefined ? r.body : r) || {};
  if (st !== 200) {
    const msg = (b.error && b.error.message) || (typeof b === "string" ? b : "");
    return { texto: null, erro: `${prov} HTTP ${st}${msg ? ": " + String(msg).slice(0, 200) : ""}` };
  }
  const x = PROVEDORES[prov].le(b);
  const preco = m.preco || { entrada: 0, saida: 0 };
  const custo = (x.tok_e * preco.entrada + x.tok_s * preco.saida) / 1e6;
  const ms = PROVEDORES[prov].latencia((r && r.headers) || {});
  if (!x.texto || x.parada === "refusal") return { texto: null, erro: `${prov} sem texto (${x.parada || "?"})`, custo_usd: custo, latencia_ms: ms };
  return { texto: x.texto, erro: null, custo_usd: custo, latencia_ms: ms };
}
