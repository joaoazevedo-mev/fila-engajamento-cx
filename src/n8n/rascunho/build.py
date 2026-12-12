#!/usr/bin/env python3
"""
Gera o workflow do n8n "Rascunho IA → Supabase (a cada 5 min)" a partir dos módulos em LIBS.

  python3 n8n/rascunho/build.py

Saída: workflow-rascunho.ts (código do Workflow SDK do n8n). Cada nó Code leva só as funções
da biblioteca que usa: edite o .js, rode roda-teste.py e regere. Mesmo padrão de n8n/progresso-lw.
O prompt de voz vem de evals/prompt_<CONFIG.PROMPT_VERSAO>.md (lido de rascunho.js) e o caso do dry-run de evals/casos_v4.json (D3).
"""
import json
import re
from pathlib import Path

AQUI = Path(__file__).resolve().parent
RAIZ = AQUI.parents[2]
LIBS = ["regras.js", "planejador.js", "guardrails.js", "provedores.js", "rascunho.js"]
LIB = "\n".join((AQUI / n).read_text(encoding="utf-8") for n in LIBS)
LIB = re.sub(r'\nif \(typeof module.*\Z', "\n", LIB, flags=re.S)
LIB = "\n".join(l for l in LIB.split("\n") if not l.lstrip().startswith("//"))
LIB = re.sub(r"\n{3,}", "\n\n", LIB).strip() + "\n"
CABECALHO = ("// GERADO de src/n8n/rascunho/*.js por build.py.\n"
             "// NÃO EDITE AQUI: edite a fonte, rode roda-teste.py e regere.\n")

VERSAO_VOZ = re.search(r'PROMPT_VERSAO:\s*"([^"]+)"', (AQUI / "rascunho.js").read_text(encoding="utf-8")).group(1)
PROMPT = (RAIZ / "evals" / f"prompt_{VERSAO_VOZ}.md").read_text(encoding="utf-8").strip()
_casos = json.loads((RAIZ / "evals" / "casos_v4.json").read_text(encoding="utf-8"))["casos"]
FATOS_TESTE = next(c for c in _casos if c["codigo"] == "D3")["fatos"]

REST = "https://SEU_PROJETO.supabase.co/rest/v1"
OPENAI = "https://api.openai.com/v1/chat/completions"
CANAL_ALERTAS = "SEU_CANAL_SLACK"   # #alertas-automação
SUPA_CRED = "{ supabaseApi: { id: 'LJAkm3MCiesYURQY', name: 'Supabase account' } }"
# credencial da OpenAI: cadastrada pelo João na tela do n8n; enquanto não existe, o nó fica sem
OPENAI_CRED = "{ openAiApi: { id: 'QUqIqN9qkngrgtoi', name: 'OpenAI account' } }"
SLACK_CRED = "{ slackApi: { id: 'JAxFkTT7SzgxIAWw', name: 'Slack · avisos MevClinic' } }"
RESPOSTA = "response: { response: { fullResponse: true, neverError: true } }"
G = "const g = (n) => $(n).all().map((i) => i.json);\n"


def js(s):
    return json.dumps(s, ensure_ascii=False)


BLOCOS, ORDEM = {}, []
for _m in re.finditer(r"^(?:function|const) ([A-Za-z_][A-Za-z0-9_]*)[\s\S]*?(?=^(?:function|const) |\Z)", LIB, flags=re.M):
    BLOCOS[_m.group(1)] = _m.group(0).rstrip() + "\n"
    ORDEM.append(_m.group(1))


def fecho(texto):
    usados, fila = set(), [texto]
    while fila:
        t = fila.pop()
        for nome in ORDEM:
            if nome not in usados and re.search(r"\b" + nome + r"\b", t):
                usados.add(nome)
                fila.append(BLOCOS[nome])
    return "".join(BLOCOS[n] for n in ORDEM if n in usados)


GLOBAIS = set("""if for while switch return function catch typeof new Object Array String Number Math Date JSON RegExp Set
    Boolean parseInt parseFloat isNaN Error Promise $ require""".split())


def confere_definidos(nome, corpo):
    """Falha o build se o nó chama uma função que não está definida nele (ex.: helper esquecido no fecho)."""
    sem_str = re.sub(r"/\*.*?\*/|//[^\n]*", "", corpo, flags=re.S)  # chamadas são nome( sem espaço; prosa em string tem espaço
    chamadas = set(re.findall(r"(?<![\w.$/|])([A-Za-z_]\w*)\(", sem_str))
    definidos = set(re.findall(r"(?:function|const|let|var)\s+([A-Za-z_]\w*)", sem_str))
    definidos |= set(re.findall(r"[(,]\s*([A-Za-z_]\w*)\s*(?=[,)=])", sem_str))  # parâmetros
    faltando = sorted(chamadas - definidos - GLOBAIS)
    if faltando:
        raise SystemExit(f"nó {nome!r} chama funções não definidas: {faltando}")


def code(var, nome, pos, entrada, saida, once=False):
    corpo = CABECALHO + fecho(entrada) + "\n// ═══ entrada deste nó ═══\n" + entrada.strip() + "\n"
    confere_definidos(nome, corpo)
    extra = " executeOnce: true," if once else ""
    return (f"const {var} = node({{\n  type: 'n8n-nodes-base.code', version: 2,\n"
            f"  config: {{ name: {js(nome)}, position: {pos},{extra}\n"
            f"    parameters: {{ mode: 'runOnceForAllItems', language: 'javaScript', jsCode: {js(corpo)} }} }},\n"
            f"  output: {saida},\n}});\n")


def supa(var, nome, pos, metodo, caminho, query=None, corpo=None, once=False, erroPara=False, prefer=None, saida="[{ statusCode: 200, body: [] }]"):
    extra = " executeOnce: true," if once else ""
    q = ""
    if query:
        q = "sendQuery: true, queryParameters: { parameters: [" + ", ".join(
            f"{{ name: {js(k)}, value: {v} }}" for k, v in query) + "] }, "
    b = f"sendBody: true, specifyBody: 'json', jsonBody: {corpo}, " if corpo else ""
    h = f"sendHeaders: true, headerParameters: {{ parameters: [{{ name: 'Prefer', value: {js(prefer)} }}] }}, " if prefer else ""
    opc = "" if erroPara else RESPOSTA
    return (f"const {var} = node({{\n  type: 'n8n-nodes-base.httpRequest', version: 4.2,\n"
            f"  config: {{ name: {js(nome)}, position: {pos},{extra}\n"
            f"    parameters: {{ method: '{metodo}', url: '{REST}/{caminho}', authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',\n"
            f"      {q}{h}{b}options: {{ {opc} }} }},\n"
            f"    credentials: {SUPA_CRED} }},\n"
            f"  output: {saida},\n}});\n")


p = ["import { workflow, node, trigger, ifElse, sticky, expr } from '@n8n/workflow-sdk';\n"]
p.append("""const gatilho = trigger({
  type: 'n8n-nodes-base.scheduleTrigger', version: 1.2,
  config: { name: 'A cada 5 min (5h50–22h)', position: [-200, 0],
    parameters: { rule: { interval: [{ field: 'cronExpression', expression: '50,55 5 * * *' },
                                     { field: 'cronExpression', expression: '*/5 6-21 * * *' }] } } },
  output: [{}],
});
const gatilhoManual = trigger({
  type: 'n8n-nodes-base.manualTrigger', version: 1,
  config: { name: 'Rodar agora (dry-run com caso do eval)', position: [-200, 200] },
  output: [{}],
});
""")
p.append(code("modo", "⚙️ Modo", "[20, 100]", """
// Disparo manual é SEMPRE dry-run: gera para um caso do eval, roda as checagens, não cria nem grava pedido.
// ⚠ $execution.mode vale 'test' ou 'production' — nunca 'manual'.
const agora = new Date();
const hoje = new Date(agora.getTime() - 3 * 3600 * 1000).toISOString().slice(0, 10);
return [{ json: { escrever: $execution.mode === 'production', agora: agora.toISOString(), hoje } }];
""", '[{ escrever: false, agora: "2026-12-02T09:00:00.000Z", hoje: "2026-12-02" }]'))
p.append("""const producao = ifElse({
  version: 2.2,
  config: { name: 'Produção?', position: [240, 100],
    parameters: { conditions: { options: { caseSensitive: true, leftValue: '', typeValidation: 'strict', version: 2 },
      conditions: [{ leftValue: expr('{{ $json.escrever }}'), operator: { type: 'boolean', operation: 'true', singleValue: true } }], combinator: 'and' } } },
});
""")
p.append(supa("cria", "Supabase · cria pedidos", "[460, 0]", "POST", "rpc/criar_pedidos_rascunho", corpo="'{}'", once=True, erroPara=True, saida="[{}]"))
p.append(supa("pega", "Supabase · pega pedidos", "[680, 0]", "POST", "rpc/pegar_pedidos_rascunho", corpo="'{\"p_limite\": 10}'", once=True, erroPara=True, saida="[{ id: 1, ticket_id: 'x', tentativas: 1 }]"))
p.append(code("pedidos", "1 · Pedidos", "[900, 100]", """
const modo = $('⚙️ Modo').first().json;
let itens;
if (modo.escrever) {
  // pegar_pedidos_rascunho devolve as linhas já marcadas 'gerando' (uma por item)
  itens = $('Supabase · pega pedidos').all().map((i) => i.json).filter((r) => r && r.id)
    .map((r) => ({ id: r.id, ticket_id: r.ticket_id, tentativas: r.tentativas, custo_usd: r.custo_usd, texto: r.texto, checagens: r.checagens }));
} else {
  itens = [{ id: 0, ticket_id: '00000000-0000-0000-0000-000000000000', tentativas: 1, custo_usd: 0, dry: true }];
}
return itens.map((json) => ({ json }));
""", '[{ id: 1, ticket_id: "x", tentativas: 1, custo_usd: 0 }]'))
p.append(supa("ticket", "Supabase · ticket", "[1120, 100]", "GET", "tickets", query=[
    ("select", "'id,user_id,cohort,motivos,ultima_carga'"), ("id", "expr('eq.{{ $json.ticket_id }}')")]))
U = "(($('Supabase · ticket').item.json.body || [])[0] || {})"
UID = f"expr(\"eq.{{{{ {U}.user_id || 'nenhum' }}}}\")"
TURMA = f"expr(\"eq.{{{{ {U}.cohort || 'nenhuma' }}}}\")"
p.append(supa("sinais", "Supabase · sinais do aluno", "[1340, 100]", "GET", "sinais_diarios", query=[
    ("select", "'cohort,last_active_date,onboarding_stage,proxima_mentoria_date,proxima_mentoria_tema,proxima_mentoria_modulo'"),
    ("user_id", UID), ("snapshot_date", f"expr(\"eq.{{{{ {U}.ultima_carga || '1900-01-01' }}}}\")")]))
# objetivo_negocio_12m (faturamento) NÃO é lido
p.append(supa("perfil", "Supabase · perfil do aluno", "[1560, 100]", "GET", "alunos_perfil", query=[
    ("select", "'respondido_em,razao_entrar,principal_barreira,barreiras,apoio_desejado,objetivo_clinico_12m'"), ("user_id", UID)]))
p.append(supa("turma", "Supabase · turma", "[1780, 100]", "GET", "turmas_notion", query=[
    ("select", "'inicio_date'"), ("turma_nome", TURMA)]))
p.append(supa("progresso", "Supabase · progresso do aluno", "[2000, 100]", "GET", "lw_progresso_aula", query=[
    ("select", "'unidade_id,modulo_n,unidade_tipo,eh_gravacao,papel,status,percentual'"),
    ("user_id", UID), ("turma", TURMA), ("modulo_n", "'not.is.null'")]))
p.append(supa("mentoriasAluno", "Supabase · mentorias do aluno", "[2220, 100]", "GET", "presencas_mentoria", query=[
    ("select", "'modulo_n,mentoria_data,tema,presente,confirmado,gravacao_assistida'"), ("user_id", UID), ("turma", TURMA)]))
p.append(code("monta", "2 · Planeja e monta a entrada", "[2440, 100]", G + f"""
const PROMPT = {js(PROMPT)};
const FATOS_TESTE = {js(FATOS_TESTE)};
const modo = $('⚙️ Modo').first().json;
const pedidos = g('1 · Pedidos');
const tks = g('Supabase · ticket'), sns = g('Supabase · sinais do aluno'), pfs = g('Supabase · perfil do aluno'),
  tms = g('Supabase · turma'), progs = g('Supabase · progresso do aluno'), ments = g('Supabase · mentorias do aluno');
return pedidos.map((p, i) => {{
  let fatos = null, erro = null;
  if (p.dry) fatos = FATOS_TESTE;
  else {{
    const tk = (corpoDe(tks[i]) || [])[0];
    const lidos = [tks, sns, pfs, tms, progs, ments].every((x) => statusDe(x[i]) === 200);
    if (!tk) erro = 'ticket não encontrado';
    else if (!lidos) erro = 'não consegui ler os dados do aluno no Supabase';
    else fatos = fatosDeTabelas({{ hoje: modo.hoje, ticket: tk, sinais: (corpoDe(sns[i]) || [])[0] || {{}},
      perfil: (corpoDe(pfs[i]) || [])[0] || null, turma: (corpoDe(tms[i]) || [])[0] || null,
      progresso: corpoDe(progs[i]) || [], mentorias: corpoDe(ments[i]) || [] }});
  }}
  const plano = fatos ? planejar(fatos) : null;
  const entrada = plano ? entradaEscritor(plano, anteriorDe(p)) : null;
  return {{ json: {{ pedido: p, plano, entrada, erroEntrada: erro,
    corpo: corpoProvedor(CONFIG.MODELO, {{ sistema: PROMPT, entrada: entrada || '-' }}) }} }};
}});
""", '[{ pedido: { id: 1 }, plano: {}, entrada: "E", erroEntrada: null, corpo: {} }]'))
cred_oa = f"\n    credentials: {OPENAI_CRED} " if OPENAI_CRED else " "
p.append(f"""const openai = node({{
  type: 'n8n-nodes-base.httpRequest', version: 4.2,
  config: {{ name: 'OpenAI · escreve o rascunho', position: [2660, 100],
    parameters: {{ method: 'POST', url: '{OPENAI}', authentication: 'predefinedCredentialType', nodeCredentialType: 'openAiApi',
      sendBody: true, specifyBody: 'json', jsonBody: expr('{{{{ JSON.stringify($json.corpo) }}}}'),
      options: {{ batching: {{ batch: {{ batchSize: 1, batchInterval: 300 }} }}, timeout: 180000, {RESPOSTA} }} }},{cred_oa}}},
  output: [{{ statusCode: 200, headers: {{}}, body: {{ choices: [] }} }}],
}});
""")
p.append(code("resultado", "3 · Confere e decide", "[2880, 100]", G + """
const modo = $('⚙️ Modo').first().json;
const montados = g('2 · Planeja e monta a entrada'), resps = g('OpenAI · escreve o rascunho');
return montados.map((m, i) => {
  const mod = leProvedor(CONFIG.MODELO, resps[i]);
  const problemas = mod.texto && m.plano ? guardrails(mod.texto, m.plano) : null;
  const patch = resultado({ pedido: m.pedido, entrada: m.entrada, erroEntrada: m.erroEntrada, modelo: mod, problemas, agora: modo.agora });
  return { json: { id: m.pedido.id, dry: !!m.pedido.dry, patch } };
});
""", '[{ id: 1, dry: false, patch: { status: "pronto" } }]'))
p.append("""const grava = ifElse({
  version: 2.2,
  config: { name: 'Grava?', position: [3100, 100],
    parameters: { conditions: { options: { caseSensitive: true, leftValue: '', typeValidation: 'strict', version: 2 },
      conditions: [{ leftValue: expr("{{ $('⚙️ Modo').first().json.escrever }}"), operator: { type: 'boolean', operation: 'true', singleValue: true } }], combinator: 'and' } } },
});
""")
p.append(supa("patch", "Supabase · grava o rascunho", "[3320, 0]", "PATCH", "rascunhos",
              query=[("id", "expr('eq.{{ $json.id }}')")], corpo="expr('{{ JSON.stringify($json.patch) }}')",
              erroPara=True, prefer="return=minimal", saida="[{}]"))
p.append(code("fecha", "4 · Fecha a rodada", "[3540, 100]", G + """
const modo = $('⚙️ Modo').first().json;
const rs = g('3 · Confere e decide').map((x) => Object.assign({ id: x.id }, x.patch));
const r = resumoRodada({ escrever: modo.escrever, resultados: rs });
// no dry-run, mostra o texto gerado para conferir na execução
if (!modo.escrever) r.amostras = rs.map((x) => ({ status: x.status, texto: x.texto, checagens: x.checagens, custo_usd: x.custo_usd, latencia_ms: x.latencia_ms }));
return [{ json: r }];
""", '[{ resumo: "x", textoAlerta: "", escrever: false }]', once=True))
p.append(f"""const temAlerta = ifElse({{
  version: 2.2,
  config: {{ name: 'Tem alerta?', position: [3760, 100],
    parameters: {{ conditions: {{ options: {{ caseSensitive: true, leftValue: '', typeValidation: 'strict', version: 2 }},
      conditions: [{{ leftValue: expr('{{{{ $json.textoAlerta }}}}'), rightValue: '', operator: {{ type: 'string', operation: 'notEmpty', singleValue: true }} }},
                   {{ leftValue: expr('{{{{ $json.escrever }}}}'), operator: {{ type: 'boolean', operation: 'true', singleValue: true }} }}], combinator: 'and' }} }} }},
}});
const slackAlerta = node({{
  type: 'n8n-nodes-base.slack', version: 2.3,
  config: {{ name: 'Alerta em #alertas-automação', position: [3980, 100],
    parameters: {{ resource: 'message', operation: 'post', select: 'channel',
      channelId: {{ __rl: true, mode: 'id', value: '{CANAL_ALERTAS}' }}, messageType: 'text', text: expr('{{{{ $json.textoAlerta }}}}'),
      otherOptions: {{ includeLinkToWorkflow: false }} }},
    credentials: {SLACK_CRED} }},
  output: [{{ ok: true }}],
}});
const seFalhar = trigger({{
  type: 'n8n-nodes-base.errorTrigger', version: 1,
  config: {{ name: 'Se algo quebrar', position: [3540, 400] }},
  output: [{{ execution: {{ lastNodeExecuted: 'x', error: {{ message: 'y' }} }} }}],
}});
""")
p.append(code("msgErro", "Mensagem de erro", "[3760, 400]", """
const x = $input.first().json || {};
const ex = x.execution || {};
return [{ json: { textoAlerta: `:rotating_light: *Rascunho IA* quebrou no nó \\`${ex.lastNodeExecuted || '?'}\\`: ${((ex.error || {}).message) || 'sem mensagem'}. Pedidos em 'gerando' voltam sozinhos em 15 min.` } }];
""", '[{ textoAlerta: "x" }]'))
p.append("""const nota = sticky('## Rascunho IA → Supabase (a cada 5 min, 5h50–22h)\n' +
  '**1. Planejador (código):** lê os fatos do aluno (ticket, sinais, perfil, turma, progresso, mentorias) e decide o plano: ' +
  'pedido principal, complemento, o que pode citar, link e prazo. Regras em `regras.js`.\n' +
  '**2. Escritor (`gpt-6-luna`):** recebe só o prompt de voz e o plano; só escreve.\n' +
  '**3. Guardrails (código):** conferem o texto contra regras fixas e contra o plano. Bloqueado volta a `pendente` e é gerado ' +
  'de novo no ciclo seguinte, recebendo o texto anterior e o que corrigir; na 3ª vez fica `reprovado`. Ressalvas não bloqueiam.\n\n' +
  '**Disparo manual = dry-run** com o caso D3 do eval: não cria nem grava pedido.\n\n' +
  'Nada de nome, e-mail ou telefone vai ao modelo; o objetivo de negócio do perfil nem é lido.\n\n' +
  'Lógica: `src/n8n/rascunho/*.js`. Não edite os nós Code aqui; edite a fonte, teste e regere.', [modo], { color: 4, position: [-240, -460], width: 680, height: 440 });

export default workflow('rascunho-ia', 'Rascunho IA → Supabase (a cada 5 min)')
  .add(gatilho).to(modo)
  .add(gatilhoManual).to(modo)
  .add(modo).to(producao.onTrue(cria.to(pega).to(pedidos)).onFalse(pedidos))
  .add(pedidos).to(ticket).to(sinais).to(perfil).to(turma).to(progresso).to(mentoriasAluno).to(monta).to(openai).to(resultado)
  .to(grava.onTrue(patch.to(fecha)).onFalse(fecha))
  .add(fecha).to(temAlerta.onTrue(slackAlerta))
  .add(seFalhar).to(msgErro).to(slackAlerta)
  .add(nota);
""")

saida = AQUI / "workflow-rascunho.ts"
saida.write_text("\n".join(p), encoding="utf-8")
print(f"gerado: {saida.name} ({saida.stat().st_size} bytes)")
