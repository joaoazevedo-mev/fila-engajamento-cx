"""Eval v4: planejador (código) → escritor (qualquer modelo) → guardrails (código), com nova tentativa que recebe o que falhou.

Usa o MESMO planejador e os MESMOS guardrails da produção (src/n8n/rascunho/*.js), pelo JavaScriptCore do macOS.

  uv run -q --python 3.12 --with openai --with anthropic evals/gerar_v4.py gpt-6-luna claude-haiku-5-5
  uv run -q --python 3.12 --with openai evals/gerar_v4.py gpt-6-luna --esforco high --casos D3,O4

Saída: evals/mensagens_v4_<prompt>_<modelo>_saida.json (fora do Git).
"""
import argparse
import json
import subprocess
import sys
import time
from pathlib import Path

AQUI = Path(__file__).parent
sys.path.insert(0, str(AQUI))
from gerar_v3 import ESFORCO_PADRAO, PRECOS, criar_cliente, gerar, provedor  # noqa: E402

RASCUNHO = AQUI.parent / "src" / "n8n" / "rascunho"
LIBS = ["regras.js", "planejador.js", "guardrails.js"]


def js(expr, dados):
    """Avalia `expr` com a biblioteca carregada e DADOS = dados; devolve o JSON resultante."""
    lib = "\n".join((RASCUNHO / n).read_text(encoding="utf-8") for n in LIBS)
    codigo = f"{lib}\nconst DADOS = {json.dumps(dados, ensure_ascii=False)};\nJSON.stringify({expr});\n"
    r = subprocess.run(["osascript", "-l", "JavaScript", "-e", codigo], capture_output=True, text=True)
    if r.returncode:
        sys.exit("erro no JavaScript:\n" + r.stderr)
    return json.loads(r.stdout)


def planos(casos):
    return js("DADOS.map((f) => { const p = planejar(f); return { plano: p, entrada: entradaEscritor(p) }; })",
              [c["fatos"] for c in casos])


def checar(textos_planos):
    return js("DADOS.map((x) => guardrails(x[0], x[1]))", textos_planos)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("modelos", nargs="+")
    ap.add_argument("--esforco", help="OpenAI: reasoning_effort; Claude: effort")
    ap.add_argument("--tentativas", type=int, default=3)
    ap.add_argument("--prompt", default="voz_v4", help="lê evals/prompt_<versao>.md (padrão: a de produção)")
    ap.add_argument("--casos", help="códigos separados por vírgula (padrão: todos)")
    a = ap.parse_args()

    sistema = (AQUI / f"prompt_{a.prompt}.md").read_text(encoding="utf-8")
    casos = json.loads((AQUI / "casos_v4.json").read_text(encoding="utf-8"))["casos"]
    if a.casos:
        quer = set(a.casos.split(","))
        casos = [c for c in casos if c["codigo"] in quer]
    pl = planos(casos)

    for modelo in a.modelos:
        prov = provedor(modelo)
        cliente = criar_cliente(prov)
        esforco = a.esforco or ESFORCO_PADRAO[prov]
        preco = PRECOS.get(modelo)
        print(f"\n═══ {modelo} (esforço {esforco or 'padrão'}, prompt {a.prompt}, até {a.tentativas} tentativas)")
        saida = {"modelo": modelo, "esforco": esforco, "prompt": a.prompt, "gerado_em": time.strftime("%Y-%m-%d %H:%M"), "casos": []}
        tot = {"pronto_1a": 0, "pronto_depois": 0, "reprovado": 0, "erro": 0, "custo": 0.0, "seg": 0.0}
        for c, p in zip(casos, pl):
            tentativas, anterior, final = [], None, "reprovado"
            for n in range(1, a.tentativas + 1):
                entrada = p["entrada"] if not anterior else js(
                    "entradaEscritor(DADOS[0], DADOS[1])", [p["plano"], anterior])
                try:
                    r = gerar(cliente, modelo, sistema, entrada, esforco)
                except Exception as e:  # noqa: BLE001
                    tentativas.append({"erro": str(e)[:300]})
                    final = "erro"
                    break
                custo = (r["tok_e"] * preco[0] + r["tok_s"] * preco[1]) / 1e6 if preco else None
                tot["custo"] += custo or 0
                tot["seg"] += r["seg"]
                probs = checar([[r["mensagem"], p["plano"]]])[0]
                bloq = [x for x in probs if x["gravidade"] == "bloqueia"]
                tentativas.append({"texto": r["mensagem"], "problemas": probs, "custo_usd": custo, "seg": round(r["seg"], 1)})
                if not bloq:
                    final = "pronto"
                    break
                anterior = {"texto": r["mensagem"], "problemas": [x["detalhe"] for x in bloq]}
            if final == "pronto":
                tot["pronto_1a" if len(tentativas) == 1 else "pronto_depois"] += 1
            else:
                tot[final] += 1
            ult = tentativas[-1]
            ressalvas = [x["detalhe"] for x in ult.get("problemas", []) if x["gravidade"] == "ressalva"]
            bloq = [x["detalhe"] for x in ult.get("problemas", []) if x["gravidade"] == "bloqueia"]
            print(f"{c['codigo']:3} {p['plano']['tipo']:10} {final:9} {len(tentativas)}x {len(ult.get('texto') or ''):>4}c"
                  f"{'  ⛔ ' + '; '.join(bloq) if bloq else ''}{'  ⚠ ' + '; '.join(ressalvas) if ressalvas else ''}")
            saida["casos"].append({"codigo": c["codigo"], "tipo": p["plano"]["tipo"], "entrada": p["entrada"],
                                   "status": final, "tentativas": tentativas})
        n = len(casos)
        print(f"── {tot['pronto_1a']}/{n} prontos de primeira · {tot['pronto_depois']} depois de corrigir · "
              f"{tot['reprovado']} reprovados · {tot['erro']} com erro · US$ {tot['custo']:.4f} · {tot['seg'] / max(n, 1):.1f}s/caso")
        saida["resumo"] = tot
        (AQUI / f"mensagens_v4_{a.prompt}_{modelo}_saida.json").write_text(json.dumps(saida, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
