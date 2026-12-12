"""Juiz (LLM) sobre as mensagens do eval v4: só o que regra em código não pega. Só anota, não bloqueia.

  uv run -q --python 3.12 --with openai evals/juiz_v4.py evals/mensagens_v4_voz_v4_gpt-6-luna_saida.json --juiz gpt-6.2-sol

Usa um modelo diferente do escritor. Grava <arquivo>_juiz.json ao lado (fora do Git).
Calibração: antes de o juiz bloquear qualquer coisa, comparar os vereditos com a avaliação da Carol (meta ≥ 90% de acordo).
"""
import argparse
import json
import sys
from collections import Counter
from pathlib import Path

AQUI = Path(__file__).parent
sys.path.insert(0, str(AQUI))
from gerar_v3 import ESFORCO_PADRAO, criar_cliente, gerar, provedor  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("arquivo")
    ap.add_argument("--juiz", default="gpt-6.2-sol")
    ap.add_argument("--prompt", default="juiz_v1")
    a = ap.parse_args()
    d = json.loads(Path(a.arquivo).read_text(encoding="utf-8"))
    if d["modelo"] == a.juiz:
        sys.exit("use um juiz diferente do modelo que escreveu")
    sistema = (AQUI / f"prompt_{a.prompt}.md").read_text(encoding="utf-8")
    prov = provedor(a.juiz)
    cli = criar_cliente(prov)
    vereditos, crit = Counter(), Counter()
    for c in d["casos"]:
        ult = c["tentativas"][-1]
        if not ult.get("texto"):
            continue
        entrada = f"PLANO:\n{c['entrada']}\n\nRASCUNHO:\n{ult['texto']}"
        r = gerar(cli, a.juiz, sistema, entrada, ESFORCO_PADRAO[prov])
        try:
            j = json.loads(r["mensagem"].strip().removeprefix("```json").removesuffix("```").strip())
        except json.JSONDecodeError:
            j = {"veredito": "erro", "justificativa": r["mensagem"][:200], "criterios": {}}
        c["juiz"] = {"modelo": a.juiz, "prompt": a.prompt, **j}
        vereditos[j.get("veredito")] += 1
        for k, v in (j.get("criterios") or {}).items():
            if v == "falha":
                crit[k] += 1
        print(f"{c['codigo']:3} {j.get('veredito', '?'):13} {j.get('justificativa', '')}")
    print(f"── {dict(vereditos)} · falhas por critério: {dict(crit)}")
    Path(a.arquivo.replace(".json", "_juiz.json")).write_text(json.dumps(d, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
