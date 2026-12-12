#!/usr/bin/env python3
"""
Monta as operações do update_workflow (conector do n8n) que levam o fluxo da v3.2 (view + checar_rascunho)
para a v4 (planejador + guardrails), a partir do workflow-rascunho.ts gerado por build.py.

  python3 src/n8n/rascunho/build.py && python3 src/n8n/rascunho/ops_v4.py > ops.json

Uso único (03/12/2026): depois da migração, os nós Code se atualizam com setNodeParameter /jsCode, como antes.
"""
import json
import re
from pathlib import Path

AQUI = Path(__file__).resolve().parent
TS = (AQUI / "workflow-rascunho.ts").read_text(encoding="utf-8")
REST = "https://SEU_PROJETO.supabase.co/rest/v1"
SUPA = {"supabaseApi": {"id": "LJAkm3MCiesYURQY", "name": "Supabase account"}}
RESP = {"response": {"response": {"fullResponse": True, "neverError": True}}}


def js_code(nome):
    for m in re.finditer(r'jsCode: ("(?:[^"\\]|\\.)*")', TS):
        anterior = re.findall(r"name: (\"[^\"]*\"|'[^']*')", TS[:m.start()])[-1]
        if json.loads(anterior.replace("'", '"')) == nome:
            return json.loads(m.group(1))
    raise SystemExit(f"nó Code não achado: {nome}")


def sticky():
    m = re.search(r"const nota = sticky\(([\s\S]*?), \[modo\]", TS)
    partes = re.findall(r"'((?:[^'\\]|\\.)*)'", m.group(1))
    return "".join(p.encode().decode("unicode_escape").encode("latin-1").decode("utf-8") for p in partes)


U = "(($('Supabase · ticket').item.json.body || [])[0] || {})"
UID = f"=eq.{{{{ {U}.user_id || 'nenhum' }}}}"
TURMA = f"=eq.{{{{ {U}.cohort || 'nenhuma' }}}}"


def get(nome, pos, tabela, params):
    return {"type": "addNode", "node": {
        "name": nome, "type": "n8n-nodes-base.httpRequest", "typeVersion": 4.2, "position": pos, "credentials": SUPA,
        "parameters": {"method": "GET", "url": f"{REST}/{tabela}", "authentication": "predefinedCredentialType",
                       "nodeCredentialType": "supabaseApi", "sendQuery": True,
                       "queryParameters": {"parameters": [{"name": k, "value": v} for k, v in params]}, "options": RESP}}}


ops = [
    {"type": "removeNode", "nodeName": "Supabase · entrada do ticket"},
    {"type": "removeNode", "nodeName": "Supabase · checa o rascunho"},
    {"type": "renameNode", "oldName": "2 · Monta a entrada", "newName": "2 · Planeja e monta a entrada"},
    {"type": "renameNode", "oldName": "OpenAI · gera o rascunho", "newName": "OpenAI · escreve o rascunho"},
    {"type": "renameNode", "oldName": "3 · Resultado", "newName": "3 · Confere e decide"},
    get("Supabase · ticket", [1120, 100], "tickets", [("select", "id,user_id,cohort,motivos,ultima_carga"), ("id", "=eq.{{ $json.ticket_id }}")]),
    get("Supabase · sinais do aluno", [1340, 100], "sinais_diarios", [
        ("select", "cohort,last_active_date,onboarding_stage,proxima_mentoria_date,proxima_mentoria_tema,proxima_mentoria_modulo"),
        ("user_id", UID), ("snapshot_date", f"=eq.{{{{ {U}.ultima_carga || '1900-01-01' }}}}")]),
    get("Supabase · perfil do aluno", [1560, 100], "alunos_perfil", [
        ("select", "respondido_em,razao_entrar,principal_barreira,barreiras,apoio_desejado,objetivo_clinico_12m"), ("user_id", UID)]),
    get("Supabase · turma", [1780, 100], "turmas_notion", [("select", "inicio_date"), ("turma_nome", TURMA)]),
    {"type": "setNodeParameter", "nodeName": "Supabase · progresso do aluno", "path": "/queryParameters/parameters", "value": [
        {"name": "select", "value": "unidade_id,modulo_n,unidade_tipo,eh_gravacao,papel,status"},
        {"name": "user_id", "value": UID}, {"name": "turma", "value": TURMA}, {"name": "modulo_n", "value": "not.is.null"}]},
    {"type": "setNodeParameter", "nodeName": "Supabase · mentorias do aluno", "path": "/queryParameters/parameters", "value": [
        {"name": "select", "value": "modulo_n,mentoria_data,tema,presente,confirmado,gravacao_assistida"},
        {"name": "user_id", "value": UID}, {"name": "turma", "value": TURMA}]},
    {"type": "addConnection", "source": "1 · Pedidos", "target": "Supabase · ticket"},
    {"type": "addConnection", "source": "Supabase · ticket", "target": "Supabase · sinais do aluno"},
    {"type": "addConnection", "source": "Supabase · sinais do aluno", "target": "Supabase · perfil do aluno"},
    {"type": "addConnection", "source": "Supabase · perfil do aluno", "target": "Supabase · turma"},
    {"type": "addConnection", "source": "Supabase · turma", "target": "Supabase · progresso do aluno"},
    {"type": "addConnection", "source": "OpenAI · escreve o rascunho", "target": "3 · Confere e decide"},
]
for nome in ["1 · Pedidos", "2 · Planeja e monta a entrada", "3 · Confere e decide", "4 · Fecha a rodada"]:
    ops.append({"type": "setNodeParameter", "nodeName": nome, "path": "/jsCode", "value": js_code(nome)})
for nome, pos in [("Supabase · progresso do aluno", [2000, 100]), ("Supabase · mentorias do aluno", [2220, 100]),
                  ("2 · Planeja e monta a entrada", [2440, 100]), ("OpenAI · escreve o rascunho", [2660, 100]),
                  ("3 · Confere e decide", [2880, 100]), ("Grava?", [3100, 100]), ("Supabase · grava o rascunho", [3320, 0]),
                  ("4 · Fecha a rodada", [3540, 100]), ("Tem alerta?", [3760, 100]), ("Alerta em #alertas-automação", [3980, 100]),
                  ("Se algo quebrar", [3540, 400]), ("Mensagem de erro", [3760, 400])]:
    ops.append({"type": "setNodePosition", "nodeName": nome, "position": pos})
ops.append({"type": "setNodeParameter", "nodeName": "Sticky Note 5664d39c", "path": "/content", "value": sticky()})
print(json.dumps(ops, ensure_ascii=False))
