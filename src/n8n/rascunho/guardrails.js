// Guardrails de saída: conferem o texto do modelo contra regras fixas e contra o plano.
//
// guardrails(texto, plano) → [{ regra, gravidade, detalhe }]
//   gravidade "bloqueia": o texto não vai para a líder; gera de novo dizendo o que corrigir.
//   gravidade "ressalva": vai para a líder com o aviso.
// Fonte única: roda no n8n e no eval (evals/gerar_v4.py chama este arquivo).
// As regras 1 a 12 são as de public.checar_rascunho (src/supabase/checar_rascunho.sql), portadas.

// Limite de palavra que entende acento (\b do JavaScript só conhece ASCII).
const LETRA = "[\\p{L}\\p{N}_]";
function rx(corpo, flags) {
  return new RegExp(`(?<!${LETRA})(?:${corpo})(?!${LETRA})`, "u" + (flags || ""));
}
function conta(texto, sub) {
  return sub ? texto.split(sub).length - 1 : 0;
}
const TITULOS_MENTORIA = ["Como avaliar", "Como prescrever", "Como acompanhar", "Como precificar", "Técnicas de Mudança",
  "Venda de PA", "Precificação de PA", "Produto de Plano de Acompanhamento", "Precificação e Avaliação de consulta",
  // módulos 8 e 9: mesmos títulos de seed_cx_mentoria_tipo_modulo.tema_curto (tema_mentoria_v1, 06/12)
  "Como se conectar", "Como desenvolver o raciocínio"];
const GENERO = "preparad[oa]s?|animad[oa]s?|bem[- ]vind[oa]s?|motivad[oa]s?|empolgad[oa]s?|sozinh[oa]s?|atrasad[oa]s?|ocupad[oa]s?|cansad[oa]s?|sumid[oa]s?";

function guardrails(texto, plano) {
  const t = String(texto || "");
  const p = plano || {};
  const out = [];
  const add = (regra, gravidade, detalhe) => out.push({ regra, gravidade, detalhe: detalhe || "" });
  const link = REGRAS.LINK;

  // 1-12: as checagens de produção
  if (t.length > 500) add("tamanho", "bloqueia", `${t.length} caracteres (máx. 500)`);
  if (conta(t, link) > 1) add("link_repetido", "bloqueia", "link mais de 1 vez");
  if (rx("te mand\\p{L}*|vou te mandar|te envi\\p{L}*|posso (te )?mandar|posso (te )?enviar|mando a grava\\p{L}*|envio a grava\\p{L}*", "i").test(t))
    add("promete_enviar", "bloqueia", "promete enviar a gravação: o aluno assiste na plataforma");
  if (rx("chamada|videochamada|ligação|ligar|call|\\d+\\s*minutos", "i").test(t))
    add("chamada", "bloqueia", "sugere chamada, ligação ou 'X minutos'");
  if (rx("você não assistiu|não assistiu|não viu", "i").test(t))
    add("afirma_nao_assistiu", "bloqueia", "afirma que o aluno não assistiu");
  if (/ver(mos)? junto o que priorizar/iu.test(t)) add("ver_junto", "bloqueia", "'ver junto o que priorizar'");
  const interno = t.match(rx("vermelho|amarelo|verde|fila|ticket|sistema|monitor\\p{L}*|desengajad\\p{L}*|status|pagamento|multa|cancelament\\p{L}*|atras\\p{L}*|boleto\\p{L}*|cobran\\p{L}*|mensalidade\\p{L}*|parcela\\p{L}*", "i"));
  if (interno) add("termo_interno", "bloqueia", `cita termo interno/proibido: "${interno[0]}"`);
  // "das mentorias Como avaliar e Como prescrever" é plural correto: conta como "mentoria" antes de cada título
  const alt = TITULOS_MENTORIA.join("|");
  const tPlural = t.replace(new RegExp(`mentorias (${alt}) e (${alt})`, "gu"), "mentoria $1 e mentoria $2");
  for (const titulo of TITULOS_MENTORIA) {
    if (new RegExp(`(?<!mentoria )(?<!${LETRA})${titulo}(?!${LETRA})`, "u").test(tPlural)) {
      add("titulo_solto", "bloqueia", `"${titulo}" sem "a mentoria" antes`);
      break;
    }
  }
  if (rx("vista", "i").test(t)) add("vista", "bloqueia", "usa 'vista' (prefira 'assistida')");
  if (t.replace(/^\s+/, "").slice(0, 10) !== "Oi, [Nome]") add("abertura", "bloqueia", "não começa com 'Oi, [Nome]'");
  if (/R\$\s*\d/u.test(t) || rx("\\d+([.,]\\d+)?\\s*(mil|k)\\s*(reais|por mês|/mês)|reais", "i").test(t))
    add("dinheiro", "bloqueia", "cita valor em dinheiro");
  if (p.falta_nao_confirmada && rx("faltou (à|a|na)|sua falta|sua ausência|(?<!se )(?<!caso )você não (participou|compareceu|esteve presente|conseguiu participar|pôde participar)|senti sua falta", "i").test(t))
    add("falta_nao_confirmada", "bloqueia", "afirma falta que ainda não foi confirmada");

  // 13-: contra o plano
  if (p.turma && !rx(`líder da turma ${p.turma}`, "i").test(t))
    add("lider_da_turma", "bloqueia", `não se apresenta como "líder da turma ${p.turma}"`);
  if (p.link && conta(t, link) !== 1) add("link_faltando", "bloqueia", "o link da plataforma tem que aparecer uma vez");
  if (!p.link && conta(t, link) > 0) add("link_sobrando", "bloqueia", "esta mensagem não leva link");
  const datas = (t.match(/(?<!\d)(\d{1,2})\/(\d{1,2})(?:\/\d{2,4})?(?!\d)/gu) || []).map((d) => {
    const [dia, mes] = d.split("/");
    return `${dia.padStart(2, "0")}/${mes.padStart(2, "0")}`;
  });
  const permitidas = ((p.pode_citar || {}).datas || []).map((d) => d.slice(0, 5));
  const vistas = {};
  for (const d of datas) {
    if (permitidas.indexOf(d) < 0) add("data_fora_do_plano", "bloqueia", `cita ${d}, que não está no que pode ser citado`);
    else if (vistas[d]) add("data_repetida", "bloqueia", `repete a data ${d}`);
    vistas[d] = true;
  }
  const podeMent = ((p.pode_citar || {}).mentorias || []).join(" | ");
  for (const titulo of TITULOS_MENTORIA) {
    if (rx(titulo).test(t) && podeMent.indexOf(titulo) < 0) add("mentoria_fora_do_plano", "bloqueia", `cita a mentoria ${titulo}, que não está no plano`);
  }
  if (rx("Encontro de Abertura", "i").test(t) && podeMent.indexOf("Encontro de Abertura") < 0)
    add("mentoria_fora_do_plano", "bloqueia", "cita o Encontro de Abertura, que não está no plano");
  if (rx("mentoria (de )?abertura", "i").test(t)) add("mentoria_abertura", "bloqueia", "diga 'o Encontro de Abertura', não 'a mentoria Abertura'");
  if (/\d+\s*%/u.test(t) || rx("\\d+\\s*aulas?|\\d+\\s*(dias|semanas)\\s*(sem|parad\\p{L}*|longe|fora)", "i").test(t))
    add("numeros", "bloqueia", "cita número de aulas, percentual ou dias sem atividade");
  if (rx("esperar a turma|aguardar a turma|prefere esperar", "i").test(t)) add("esperar_turma", "bloqueia", "oferece esperar a turma começar");
  if (!/\?\s*(\p{Extended_Pictographic}️?\s*)?$/u.test(t)) add("pergunta_final", "bloqueia", "não termina com uma pergunta");

  // ressalvas: vão para a líder, não bloqueiam
  const emojis = t.match(/\p{Extended_Pictographic}/gu) || [];
  if (emojis.length > 1) add("emojis", "ressalva", `${emojis.length} emojis (máx. 1)`);
  const gen = t.match(rx(GENERO, "i"));
  if (gen) add("genero", "ressalva", `palavra com gênero: "${gen[0]}"`);
  if (/\n\s*\n/u.test(t)) add("paragrafos", "ressalva", "mais de um parágrafo");
  if (conta(t, "?") > 1) add("perguntas", "ressalva", `${conta(t, "?")} perguntas (o ideal é uma, no final)`);
  return out;
}
function bloqueios(problemas) {
  return (problemas || []).filter((x) => x.gravidade === "bloqueia");
}
