#!/usr/bin/env python3
"""
Gera o workflow do n8n "Progresso LW → tabela (diário)" a partir do progresso-lw.js.

  python3 n8n/progresso-lw/build.py

Saída: workflow-progresso-lw.ts (código do Workflow SDK do n8n). Cada nó Code leva a
biblioteca inteira + a sua entrada: edite o .js, rode roda-teste.py e regere.
Mesmo padrão do fluxo "Presença Meet → LW" (mevclinic-student-platform/onboarding/tools/n8n).
"""
import json
import re
from pathlib import Path

AQUI = Path(__file__).resolve().parent
LIB = (AQUI / "progresso-lw.js").read_text(encoding="utf-8")
LIB = re.sub(r'\nif \(typeof module.*\Z', "\n", LIB, flags=re.S)
LIB = "\n".join(l for l in LIB.split("\n") if not l.lstrip().startswith("//"))
LIB = re.sub(r"\n{3,}", "\n\n", LIB).strip() + "\n"
CABECALHO = ("// GERADO de src/n8n/progresso-lw/progresso-lw.js por build.py.\n"
             "// NÃO EDITE AQUI: edite a fonte, rode roda-teste.py e regere.\n")

ESCOLA = "https://aulas.mevbrasil.com.br/admin/api/v2"
CANAL_ALERTAS = "SEU_CANAL_SLACK"   # #alertas-automação
SUPA = "https://SEU_PROJETO.supabase.co/rest/v1/lw_progresso_aula"
SUPA_MENTORIAS = "https://SEU_PROJETO.supabase.co/rest/v1/presencas_mentoria"
# credencial Supabase (service_role) cadastrada pelo João no projeto pessoal dele no n8n
SUPA_CRED_ID = "LJAkm3MCiesYURQY"
SUPA_CRED = "{ supabaseApi: { id: '" + SUPA_CRED_ID + "', name: 'Supabase account' } }"
COLS = [("data_foto", "string"), ("lw_user_id", "string"), ("turma", "string"), ("curso_id", "string"),
        ("papel", "string"), ("secao", "string"), ("modulo_n", "number"), ("unidade_id", "string"),
        ("unidade_titulo", "string"), ("unidade_tipo", "string"), ("eh_gravacao", "boolean"),
        ("status", "string"), ("percentual", "number"), ("tempo_s", "number"), ("duracao_s", "number")]
LW_CRED = "{ httpCustomAuth: { id: 'L47KkpGA7ckY5GvN', name: 'LW · acesso MevClinic' } }"
SLACK_CRED = "{ slackApi: { id: 'JAxFkTT7SzgxIAWw', name: 'Slack · avisos MevClinic' } }"
PAGINADO = ("pagination: { pagination: { parameters: { parameters: [{ name: 'page', value: '={{ $pageCount + 1 }}' }] }, "
            "paginationCompleteWhen: 'other', completeExpression: '={{ $response.statusCode !== 200 || !$response.body.meta || "
            "$response.body.meta.page >= $response.body.meta.totalPages }}', limitPagesFetched: true, maxRequests: 50, requestInterval: 350 } }, ")
RESPOSTA = "response: { response: { fullResponse: true, neverError: true } }"
G = "const g = (n) => $(n).all().map((i) => i.json);\n"
# junta cada resposta de um nó HTTP com o item que a pediu (pairedItem)
PAR = ("function comPedido(noHttp, noPedido) {\n"
       "  const pedidos = g(noPedido);\n"
       "  return $(noHttp).all().map((it) => {\n"
       "    const pi = Array.isArray(it.pairedItem) ? it.pairedItem[0] : it.pairedItem;\n"
       "    const p = pedidos[pi && pi.item != null ? pi.item : 0] || {};\n"
       "    return Object.assign({}, p, it.json);\n"
       "  });\n"
       "}\n")


def js(s):
    return json.dumps(s, ensure_ascii=False)


# Blocos de topo da biblioteca (function X / const X): cada nó leva só o que usa,
# o fecho transitivo das dependências da sua entrada.
BLOCOS = {}
ORDEM = []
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


def code(var, nome, pos, entrada, saida, once=False):
    corpo = CABECALHO + fecho(entrada) + "\n// ═══ entrada deste nó ═══\n" + entrada.strip() + "\n"
    extra = " executeOnce: true," if once else ""
    return (f"const {var} = node({{\n  type: 'n8n-nodes-base.code', version: 2,\n"
            f"  config: {{ name: {js(nome)}, position: {pos},{extra}\n"
            f"    parameters: {{ mode: 'runOnceForAllItems', language: 'javaScript', jsCode: {js(corpo)} }} }},\n"
            f"  output: {saida},\n}});\n")


def http(var, nome, pos, url, opcoes, once=False):
    extra = " executeOnce: true," if once else ""
    return (f"const {var} = node({{\n  type: 'n8n-nodes-base.httpRequest', version: 4.2,\n"
            f"  config: {{ name: {js(nome)}, position: {pos},{extra}\n"
            f"    parameters: {{ method: 'GET', url: {url}, authentication: 'genericCredentialType', genericAuthType: 'httpCustomAuth',\n"
            f"      options: {{ {opcoes}{RESPOSTA} }} }},\n"
            f"    credentials: {LW_CRED} }},\n"
            f"  output: [{{ statusCode: 200, body: {{}} }}],\n}});\n")


def schema():
    return "[" + ", ".join(
        f"{{ id: '{c}', displayName: '{c}', required: false, defaultMatch: false, display: true, type: '{t}', canBeUsedToMatch: true }}"
        for c, t in COLS) + "]"


p = []
p.append("import { workflow, node, trigger, ifElse, sticky, expr } from '@n8n/workflow-sdk';\n")
p.append("""const gatilhoDiario = trigger({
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
""")
p.append(code("modo", "⚙️ Modo", "[20, 100]", """
// Disparo manual é SEMPRE dry-run: lê tudo, monta as linhas, não grava nem avisa no Slack.
// ⚠ $execution.mode vale 'test' ou 'production' — nunca 'manual'.
return fase0Modo({ agora: new Date(), escrever: $execution.mode === 'production' }).map((json) => ({ json }));
""", '[{ escrever: false, data_foto: "2026-11-30" }]'))
p.append(http("lwGrupos", "LW · grupos de turma", "[240, 100]", f"'{ESCOLA}/user_groups'", PAGINADO, once=True))
p.append(code("cursos", "1 · Cursos das turmas", "[460, 100]", G + """
const r = fase1Cursos({ paginasGrupos: g('LW · grupos de turma') });
const itens = r.itens.length ? r.itens : [{ sentinela: true, curso_id: 'sentinela-invalido', turma: '' }];
// o pacote (erros e avisos) vai no primeiro item
return itens.map((json, i) => ({ json: i === 0 ? Object.assign({}, json, { pacote: { erros: r.erros, avisos: r.avisos } }) : json }));
""", '[{ turma: "NCL69", curso_id: "mentorias-trilha-fundamental-mevclinic-40-turma-69", formato: "mentorias", curso_teoria: "trilha-fundamental-mevclinic4" }]'))
p.append(http("lwMatriculados", "LW · matriculados no curso", "[680, 100]",
              "expr('" + ESCOLA + "/courses/{{ $json.curso_id }}/users')", PAGINADO))
p.append(code("pares", "2 · Pares aluno × curso", "[900, 100]", G + PAR + """
const cursosItens = g('1 · Cursos das turmas').filter((c) => !c.sentinela);
const r = fase2Pares({ cursos: cursosItens, paginasMatriculados: comPedido('LW · matriculados no curso', '1 · Cursos das turmas') });
const itens = r.pares.length ? r.pares : [{ sentinela: true, lw_user_id: '000000000000000000000000', curso_id: 'sentinela-invalido' }];
return itens.map((json, i) => ({ json: i === 0 ? Object.assign({}, json, { pacote: { erros: r.erros } }) : json }));
""", '[{ lw_user_id: "6a0000000000000000000000", turma: "NCL69", curso_id: "trilha-fundamental-mevclinic4", papel: "teoria" }]'))
p.append(http("lwProgresso", "LW · progresso do aluno", "[1120, 100]",
              "expr('" + ESCOLA + "/users/{{ $json.lw_user_id }}/courses/{{ $json.curso_id }}/progress')",
              "batching: { batch: { batchSize: 1, batchInterval: 350 } }, "))
p.append(code("linhas", "3 · Linhas da foto", "[1340, 100]", G + PAR + """
const modo = $('⚙️ Modo').first().json;
const respostas = comPedido('LW · progresso do aluno', '2 · Pares aluno × curso').filter((r) => !r.sentinela);
const r = fase3Linhas({ data_foto: modo.data_foto, respostas });
const pacote = {
  data_foto: modo.data_foto, escrever: modo.escrever, linhas: r.linhas.length,
  pares: respostas.length, gravacoes: r.linhas.filter((l) => l.eh_gravacao).length,
  turmas: Array.from(new Set(r.linhas.map((l) => l.turma))).sort(),
  erros: [].concat(($('1 · Cursos das turmas').first().json.pacote || {}).erros || [],
                   ($('2 · Pares aluno × curso').first().json.pacote || {}).erros || [], r.erros),
  avisos: ($('1 · Cursos das turmas').first().json.pacote || {}).avisos || [],
  secoes: resumoSecoes(r.linhas),
};
const itens = r.linhas.length ? r.linhas : [{ vazio: true }];
return itens.map((json, i) => ({ json: i === 0 ? Object.assign({}, json, { pacote }) : json }));
""", '[{ data_foto: "2026-11-30", lw_user_id: "6a0000000000000000000000", turma: "NCL67", curso_id: "trilha-fundamental-ncl67", papel: "trilha_turma", secao: "Módulo 2", modulo_n: 2, unidade_id: "u", unidade_titulo: "Gravação Mentoria - Avaliar", unidade_tipo: "video", eh_gravacao: true, status: "not_completed", percentual: 85, tempo_s: 60, duracao_s: 100 }]'))
p.append("""const escreve = ifElse({
  version: 2.2,
  config: { name: 'Grava?', position: [1560, 100],
    parameters: { conditions: { options: { caseSensitive: true, leftValue: '', typeValidation: 'loose', version: 2 },
      conditions: [{ leftValue: expr("{{ $('⚙️ Modo').first().json.escrever }}"), operator: { type: 'boolean', operation: 'true', singleValue: true } },
                   { leftValue: expr('{{ $json.unidade_id }}'), rightValue: '', operator: { type: 'string', operation: 'notEmpty', singleValue: true } }], combinator: 'and' } } },
});
""")
p.append(code("lotes", "Lotes para o Supabase", "[1780, 0]", """
// só chegam aqui as linhas de uma rodada agendada (Grava? = sim)
return faseLotes({ linhas: $input.all().map((i) => i.json), tamanho: 500 }).map((json) => ({ json }));
""", '[{ linhas: [] }]'))
p.append(f"""const grava = node({{
  type: 'n8n-nodes-base.httpRequest', version: 4.2,
  config: {{ name: 'Supabase · grava a foto (upsert)', position: [2000, 0],
    parameters: {{ method: 'POST', url: '{SUPA}',
      authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',
      sendQuery: true, queryParameters: {{ parameters: [{{ name: 'on_conflict', value: 'user_id,curso_id,unidade_id' }}] }},
      sendHeaders: true, headerParameters: {{ parameters: [{{ name: 'Prefer', value: 'resolution=merge-duplicates,return=minimal' }}] }},
      sendBody: true, specifyBody: 'json', jsonBody: expr('{{{{ JSON.stringify($json.linhas) }}}}'),
      options: {{ batching: {{ batch: {{ batchSize: 1, batchInterval: 200 }} }} }} }},
    credentials: {SUPA_CRED} }},
  output: [{{}}],
}});
""")
p.append(code("decideApagar", "5 · Apaga a foto anterior?", "[2220, 0]", """
// se qualquer lote falhou, o n8n já parou antes daqui (e o alerta de erro sai)
const pacote = $('3 · Linhas da foto').first().json.pacote || {};
return [{ json: { apagar: podeApagar(pacote), data_foto: pacote.data_foto } }];
""", '[{ apagar: true, data_foto: "2026-12-02" }]', once=True))
p.append(f"""const seApaga = ifElse({{
  version: 2.2,
  config: {{ name: 'Apaga?', position: [2440, 0],
    parameters: {{ conditions: {{ options: {{ caseSensitive: true, leftValue: '', typeValidation: 'strict', version: 2 }},
      conditions: [{{ leftValue: expr('{{{{ $json.apagar }}}}'), operator: {{ type: 'boolean', operation: 'true', singleValue: true }} }}], combinator: 'and' }} }} }},
}});
const apaga = node({{
  type: 'n8n-nodes-base.httpRequest', version: 4.2,
  config: {{ name: 'Supabase · apaga fotos antigas', position: [2660, -100], executeOnce: true,
    parameters: {{ method: 'DELETE', url: '{SUPA}',
      authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',
      sendQuery: true, queryParameters: {{ parameters: [{{ name: 'data_foto', value: expr('lt.{{{{ $json.data_foto }}}}') }}] }},
      sendHeaders: true, headerParameters: {{ parameters: [{{ name: 'Prefer', value: 'return=minimal' }}] }},
      options: {{}} }},
    credentials: {SUPA_CRED} }},
  output: [{{}}],
}});
""")
p.append(f"""const mentorias = node({{
  type: 'n8n-nodes-base.httpRequest', version: 4.2,
  config: {{ name: 'Supabase · mentorias dos últimos 30 dias', position: [2880, 100], executeOnce: true,
    parameters: {{ method: 'GET', url: '{SUPA_MENTORIAS}',
      authentication: 'predefinedCredentialType', nodeCredentialType: 'supabaseApi',
      sendQuery: true, queryParameters: {{ parameters: [
        {{ name: 'select', value: 'turma,modulo_n,mentoria_data,tema' }},
        {{ name: 'mentoria_data', value: expr('gte.{{{{ $now.minus({{ days: 30 }}).toISODate() }}}}') }}] }},
      options: {{ {RESPOSTA} }} }},
    credentials: {SUPA_CRED} }},
  output: [{{ statusCode: 200, body: [] }}],
}});
""")
p.append(code("fecha", "4 · Fecha a rodada", "[3100, 100]", """
// mentoria que passou do prazo sem gravação na LW entra como aviso (padrão: sobe até o dia seguinte)
const pacote = $('3 · Linhas da foto').first().json.pacote || {};
const resp = $('Supabase · mentorias dos últimos 30 dias').first().json;
const avisosGravacao = resp.statusCode === 200 && Array.isArray(resp.body)
  ? faseGravacoes({ data_foto: pacote.data_foto, turmas: pacote.turmas, secoes: pacote.secoes, mentorias: resp.body })
  : [`não consegui ler as mentorias no Supabase (HTTP ${resp.statusCode}); a checagem de gravação não rodou`];
return fase4Fecha(Object.assign({}, pacote, { avisos: [].concat(pacote.avisos || [], avisosGravacao) })).map((json) => ({ json }));
""", '[{ resumo: "x", textoAlerta: "", escrever: false }]', once=True))
p.append(f"""const temAlerta = ifElse({{
  version: 2.2,
  config: {{ name: 'Tem alerta?', position: [3320, 100],
    parameters: {{ conditions: {{ options: {{ caseSensitive: true, leftValue: '', typeValidation: 'strict', version: 2 }},
      conditions: [{{ leftValue: expr('{{{{ $json.textoAlerta }}}}'), rightValue: '', operator: {{ type: 'string', operation: 'notEmpty', singleValue: true }} }},
                   {{ leftValue: expr('{{{{ $json.escrever }}}}'), operator: {{ type: 'boolean', operation: 'true', singleValue: true }} }}], combinator: 'and' }} }} }},
}});
const slackAlerta = node({{
  type: 'n8n-nodes-base.slack', version: 2.3,
  config: {{ name: 'Alerta em #alertas-automação', position: [3540, 100],
    parameters: {{ resource: 'message', operation: 'post', select: 'channel',
      channelId: {{ __rl: true, mode: 'id', value: '{CANAL_ALERTAS}' }}, messageType: 'text', text: expr('{{{{ $json.textoAlerta }}}}'),
      otherOptions: {{ includeLinkToWorkflow: false }} }},
    credentials: {SLACK_CRED} }},
  output: [{{ ok: true }}],
}});
const seFalhar = trigger({{
  type: 'n8n-nodes-base.errorTrigger', version: 1,
  config: {{ name: 'Se algo quebrar', position: [2880, 400] }},
  output: [{{ execution: {{ lastNodeExecuted: 'x', error: {{ message: 'y' }} }} }}],
}});
""")
p.append(code("msgErro", "Mensagem de erro", "[3100, 400]", """
return faseErro({ erro: $input.first().json }).map((json) => ({ json }));
""", '[{ textoAlerta: "x" }]'))
p.append("""const nota = sticky('## Progresso LW → Supabase (diário)\\n' +
  'Todo dia às 4h30, antes da carga e da geração dos rascunhos. Lê os grupos de turma da LW (tag mevclinic), acha o curso de cada turma, ' +
  'lista os matriculados e puxa o progresso por aula. Grava (upsert) uma linha por aluno × aula em `public.lw_progresso_aula` no Supabase. ' +
  'Só apaga a foto anterior se a de hoje veio inteira, sem nenhum erro.\\n\\n' +
  '**Disparo manual = dry-run.** Só a execução agendada grava e avisa no Slack.\\n\\n' +
  'Gravação = vídeo com título começando por "Gravação", na seção da mentoria. Assistida = `status` completed (o percentual sobe pulando o vídeo). ' +
  'Mentoria sem gravação depois do dia seguinte vira aviso em #alertas-automação.\\n\\n' +
  'Quem usa: a falta compensada do Felipe (`atualizar_presencas`, flag `falta_compensada_ativa`).\\n\\n' +
  'Lógica: `src/n8n/progresso-lw/progresso-lw.js`. Não edite os nós Code aqui; edite a fonte, teste e regere.', [modo], { color: 4, position: [-240, -380], width: 620, height: 360 });

export default workflow('progresso-lw', 'Progresso LW → Supabase (diário)')
  .add(gatilhoDiario).to(modo)
  .add(gatilhoManual).to(modo)
  .add(modo).to(lwGrupos).to(cursos).to(lwMatriculados).to(pares).to(lwProgresso).to(linhas)
  .to(escreve.onTrue(lotes.to(grava).to(decideApagar).to(seApaga.onTrue(apaga.to(mentorias)).onFalse(mentorias))).onFalse(mentorias))
  .add(mentorias).to(fecha).to(temAlerta.onTrue(slackAlerta))
  .add(seFalhar).to(msgErro).to(slackAlerta)
  .add(nota);
""")

saida = AQUI / "workflow-progresso-lw.ts"
saida.write_text("\n".join(p), encoding="utf-8")
print(f"gerado: {saida.name} ({saida.stat().st_size} bytes)")
