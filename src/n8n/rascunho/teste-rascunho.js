// Teste do rascunho.js (orquestração), sem rede e sem credencial:
//   python3 src/n8n/rascunho/roda-teste.py   (sem Node, usa o JavaScriptCore do macOS)
// Planejador, guardrails e provedores têm o teste deles em teste-planejador.js.

const L = require("./rascunho.js");

let ok = 0, falhou = 0;
function teste(nome, fn) {
  try { fn(); ok++; console.log("  ✓ " + nome); }
  catch (e) { falhou++; console.log("  ✗ " + nome + "\n      " + e.message); }
}
function igual(a, b, oque) {
  const x = JSON.stringify(a), y = JSON.stringify(b);
  if (x !== y) throw new Error(`${oque || ""}\n      obtido:   ${x}\n      esperado: ${y}`);
}

console.log("resultado / resumoRodada");
const agora = "2026-12-02T09:00:00Z";
const ok1 = { texto: "Oi, [Nome]!", custo_usd: 0.0005, latencia_ms: 4000 };
const B = (d) => ({ regra: "x", gravidade: "bloqueia", detalhe: d });
const R = (d) => ({ regra: "y", gravidade: "ressalva", detalhe: d });
teste("passou: pronto, ressalvas anotadas, custo soma as tentativas, versão do prompt e das regras", () => {
  const r = L.resultado({ pedido: { tentativas: 2, custo_usd: 0.0004 }, entrada: "E", modelo: ok1, problemas: [R("2 emojis")], agora });
  igual([r.status, r.texto, r.checagens, r.custo_usd, r.gerado_em, r.modelo, r.prompt_versao],
    ["pronto", "Oi, [Nome]!", ["ressalva: 2 emojis"], 0.0009, agora, "gpt-6-luna", CONFIG.PROMPT_VERSAO + "+regras_v1"]);
});
teste("bloqueado volta a pendente até a última tentativa, depois reprovado", () => {
  const r1 = L.resultado({ pedido: { tentativas: 2 }, entrada: "E", modelo: ok1, problemas: [B("x"), R("y")], agora });
  igual([r1.status, r1.checagens, r1.gerado_em], ["pendente", ["x", "ressalva: y"], null]);
  const r3 = L.resultado({ pedido: { tentativas: 3 }, entrada: "E", modelo: ok1, problemas: [B("x")], agora });
  igual([r3.status, r3.gerado_em], ["reprovado", agora]);
});
teste("erro de API, de entrada ou dos guardrails vira erro", () => {
  igual(L.resultado({ pedido: { tentativas: 1 }, entrada: "E", modelo: { texto: null, erro: "openai HTTP 500" }, agora }).erro, "openai HTTP 500");
  igual(L.resultado({ pedido: {}, erroEntrada: "ticket sem dados", modelo: ok1, problemas: [], agora }).status, "erro");
  igual(L.resultado({ pedido: {}, entrada: "E", modelo: ok1, problemas: null, agora }).erro, "guardrails não rodaram");
});
teste("anteriorDe: só com texto e bloqueio; ressalva não conta", () => {
  igual(L.anteriorDe({ texto: "T", checagens: ["x", "ressalva: y"] }), { texto: "T", problemas: ["x"] });
  igual(L.anteriorDe({ texto: "T", checagens: ["ressalva: y"] }), null);
  igual(L.anteriorDe({ texto: null, checagens: ["x"] }), null);
});
teste("resumo só alerta com erro", () => {
  igual(L.resumoRodada({ escrever: true, resultados: [{ id: 1, status: "pronto" }] }).textoAlerta, "");
  const r = L.resumoRodada({ escrever: true, resultados: [{ id: 1, status: "pendente", checagens: ["x"] }, { id: 2, status: "erro", erro: "openai HTTP 500" }] });
  igual(r.resumo, "2 pedidos · 0 prontos · 1 para gerar de novo · 0 reprovados · 1 com erro");
  igual(r.linhas, ["1 → pendente (x)", "2 → erro"]);
  if (r.textoAlerta.indexOf("pedido 2: openai HTTP 500") < 0) throw new Error(r.textoAlerta);
});
teste("a entrada do escritor leva o retorno da tentativa anterior", () => {
  const p = L.planejar({ turma: "NCL99", hoje: "2026-12-03", motivos: [], onboarding_concluido: false, mentorias: [], gravacoes: {}, modulos: {} });
  const e = L.entradaEscritor(p, L.anteriorDe({ texto: "Oi", checagens: ["não termina com uma pergunta"] }));
  if (e.indexOf("Sua versão anterior foi reprovada") < 0 || e.indexOf("não termina com uma pergunta") < 0) throw new Error(e);
});

console.log(`\n${ok} passaram · ${falhou} falharam`);
process.exit(falhou ? 1 : 0);
