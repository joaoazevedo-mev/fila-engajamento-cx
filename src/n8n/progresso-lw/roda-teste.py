#!/usr/bin/env python3
"""
Roda `teste-progresso-lw.js` SEM Node — esta máquina não tem Node instalado.

  python3 n8n/progresso-lw/roda-teste.py

Usa o JavaScriptCore que vem no macOS, pelo `osascript -l JavaScript`. Junta a
biblioteca e o teste num arquivo só e troca as duas coisas que são de Node:
o `module.exports` do fim da biblioteca vira `const L = {...}`, e o `require`
e o `process.exit` do teste saem.

Tendo Node, `node n8n/progresso-lw/teste-progresso-lw.js` roda igual e é preferível.
"""
import re
import subprocess
import sys
from pathlib import Path

AQUI = Path(__file__).resolve().parent
LIB = AQUI / "progresso-lw.js"
TESTE = AQUI / "teste-progresso-lw.js"

RE_EXPORTS = re.compile(
    r'if \(typeof module[^\n]*\n\s*module\.exports = \{(.*?)\};\n\}\s*',
    re.S)


def main():
    lib = LIB.read_text(encoding="utf-8")
    m = RE_EXPORTS.search(lib)
    if not m:
        sys.exit("não achei o bloco module.exports no fim de progresso-lw.js")
    lib = lib[:m.start()] + "const L = {" + m.group(1) + "};\n"

    teste = TESTE.read_text(encoding="utf-8")
    teste = re.sub(r'^const L = require\([^\n]*\n', '', teste, flags=re.M)
    teste = re.sub(r'^process\.exit\([^\n]*\n', '', teste, flags=re.M)
    # o JXA não tem process; o placar sai no texto e é conferido aqui
    junto = lib + "\n" + teste + "\n"

    r = subprocess.run(["osascript", "-l", "JavaScript", "-e", junto],
                       capture_output=True, text=True)
    saida = (r.stdout or "") + (r.stderr or "")
    print(saida.rstrip())

    placar = re.search(r'(\d+) passaram · (\d+) falharam', saida)
    if not placar:
        sys.exit("\n⛔ o teste não chegou ao fim — veja o erro acima")
    if int(placar.group(2)):
        sys.exit(1)


if __name__ == "__main__":
    main()
