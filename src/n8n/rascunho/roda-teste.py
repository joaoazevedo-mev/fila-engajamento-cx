#!/usr/bin/env python3
"""
Roda os testes da biblioteca do rascunho SEM Node — esta máquina não tem Node instalado.

  python3 src/n8n/rascunho/roda-teste.py

Usa o JavaScriptCore que vem no macOS, pelo `osascript -l JavaScript`. Junta os módulos
(LIBS, na ordem) e cada teste num arquivo só e troca o que é de Node: os `module.exports`
saem, o `require` do teste vira `const L = {...}` e o `process.exit` sai.
O teste do planejador recebe evals/casos_v4.json como CASOS_V4.
"""
import re
import shutil
import subprocess
import sys
from pathlib import Path

AQUI = Path(__file__).resolve().parent
RAIZ = AQUI.parents[2]
LIBS = ["regras.js", "planejador.js", "guardrails.js", "provedores.js", "rascunho.js"]
TESTES = ["teste-rascunho.js", "teste-planejador.js"]

RE_EXPORTS = re.compile(r'if \(typeof module[^\n]*\n\s*module\.exports = \{(.*?)\};\n\}\s*', re.S)


def biblioteca():
    """Os módulos juntos, sem os module.exports; devolve (código, nomes exportados por rascunho.js)."""
    partes, exportados = [], ""
    for nome in LIBS:
        t = (AQUI / nome).read_text(encoding="utf-8")
        m = RE_EXPORTS.search(t)
        if m:
            exportados = m.group(1)
            t = t[:m.start()]
        partes.append(t)
    return "\n".join(partes), exportados


def roda(js):
    # macOS: JavaScriptCore pelo osascript. Fora do Mac (ex.: CI, sessão na nuvem): Node, se existir.
    cmd = ["osascript", "-l", "JavaScript", "-e", js] if shutil.which("osascript") else ["node", "-e", js]
    r = subprocess.run(cmd, capture_output=True, text=True)
    return (r.stdout or "") + (r.stderr or "")


def main():
    lib, exportados = biblioteca()
    casos = (RAIZ / "evals" / "casos_v4.json").read_text(encoding="utf-8")
    falhas = 0
    for nome in TESTES:
        teste = (AQUI / nome).read_text(encoding="utf-8")
        teste = re.sub(r'^const L = require\([^\n]*\n', '', teste, flags=re.M)
        teste = re.sub(r'^process\.exit\([^\n]*\n', '', teste, flags=re.M)
        junto = lib + "\nconst L = {" + exportados + "};\nconst CASOS_V4 = " + casos + ";\n" + teste + "\n"
        print(f"── {nome}")
        saida = roda(junto)
        print(saida.rstrip())
        placar = re.search(r'(\d+) passaram · (\d+) falharam', saida)
        if not placar:
            sys.exit(f"\n⛔ {nome} não chegou ao fim — veja o erro acima")
        falhas += int(placar.group(2))
    if falhas:
        sys.exit(1)


if __name__ == "__main__":
    main()
