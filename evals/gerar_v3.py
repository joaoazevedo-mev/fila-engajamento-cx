"""Gera as mensagens do prompt v3 para os casos de evals/casos_v3.json, em um ou mais modelos,
e roda as checagens automáticas. Funciona com a API da OpenAI e com a da Anthropic: o provedor sai
do nome do modelo ("claude-..." vai para a Anthropic; o resto vai para a OpenAI).

Rodar com Python moderno + SDK (o python3 do macOS é antigo):
  uv run --python 3.12 --with openai evals/gerar_v3.py --listar openai          # modelos que a chave enxerga
  uv run --python 3.12 --with openai evals/gerar_v3.py MODELO_A MODELO_B        # gera e monta a comparação às cegas
  uv run --python 3.12 --with openai evals/gerar_v3.py MODELO_A --tentativas 3  # refaz se falhar nas checagens
  uv run --python 3.12 --with openai evals/gerar_v3.py MODELO_A --esforco low   # só para modelos com raciocínio
  uv run --python 3.12 --with openai evals/gerar_v3.py MODELO_A --prompt v3_1   # outro prompt (evals/prompt_v3_1.md)

Por padrão --tentativas 1: mede o modelo cru, sem refazer. Use 3 para simular a produção com nova tentativa.
Para modelos Claude, troque --with openai por --with anthropic.

Chaves (nunca no código): OPENAI_API_KEY no ambiente ou em ~/.openai_credenciais.env;
ANTHROPIC_API_KEY no ambiente ou em ~/.anthropic_credenciais.env.
Saídas (não commitar):
  evals/mensagens_<prompt>_<modelo>_saida.json   resultado de cada modelo (<prompt> = v3, v3_1...)
  evals/comparacao_v3_cega_saida.json      mensagens embaralhadas como A/B para a Carol
  evals/comparacao_v3_gabarito_saida.json  qual letra é qual modelo (não mostrar à Carol)
"""
import argparse
import json
import os
import random
import re
import sys
import time
from pathlib import Path

AQUI = Path(__file__).parent
LINK = "https://aulas.mevbrasil.com.br/"
MAX_TOKENS = 8000  # folga para modelos com raciocínio; a mensagem em si tem ~150 tokens

# US$ por milhão de tokens (entrada, saída). Só entra preço conferido na página oficial do provedor.
# Modelo fora da tabela roda normalmente; o custo sai como null e os tokens ficam registrados.
PRECOS = {
    "claude-haiku-5-5": (0.10, 0.50),   # Anthropic, tabela de 03/11/2026
    "claude-sonnet-5-5": (2.00, 10.00),
    "claude-opus-5-5": (4.00, 20.00),
    "gpt-6-luna": (0.10, 0.50),         # OpenAI, página do modelo em developers.openai.com, 25/11/2026
    "gpt-6.2-sol": (2.00, 10.00),       # idem
}
# Fallback no servidor quando o modelo recusa: só Sonnet/Opus 5.5 (Anthropic).
COM_FALLBACK = {"claude-sonnet-5-5", "claude-opus-5-5"}
CHAVES = {
    "anthropic": ("ANTHROPIC_API_KEY", ".anthropic_credenciais.env"),
    "openai": ("OPENAI_API_KEY", ".openai_credenciais.env"),
}
ESFORCO_PADRAO = {"anthropic": "medium", "openai": None}  # None = padrão do modelo


def provedor(modelo):
    return "anthropic" if modelo.startswith("claude-") else "openai"


def carregar_chave(prov):
    var, nome = CHAVES[prov]
    if os.environ.get(var):
        return
    p = Path.home() / nome
    if p.exists():
        for linha in p.read_text().splitlines():
            if linha.startswith(f"{var}="):
                os.environ[var] = linha.split("=", 1)[1].strip().strip("\"'")
    if not os.environ.get(var):
        sys.exit(f"Falta {var} (preencha {p})")


def criar_cliente(prov):
    carregar_chave(prov)
    if prov == "anthropic":
        import anthropic
        return anthropic.Anthropic()
    import openai
    return openai.OpenAI()


# Falta ainda não confirmada: a entrada traz esse trecho quando a presença manual ainda pode chegar.
FALTA_A_CONFIRMAR = "sem presença registrada até agora"


def checar(msg, entrada=None):
    """Checagens automáticas, iguais às de produção (public.checar_rascunho no Supabase,
    cópia em src/supabase/checar_rascunho.sql). Devolve a lista de problemas encontrados.
    A entrada só é usada na regra 12 (falta ainda não confirmada)."""
    m = msg.lower()
    probs = []
    if len(msg) > 500:  # 1
        probs.append(f"{len(msg)} caracteres (máx. 500)")
    if msg.count(LINK) > 1:  # 2
        probs.append("link mais de 1 vez")
    if re.search(r"\b(te mand|vou te mandar|te envi|posso (te )?mandar|posso (te )?enviar|mando a grava|envio a grava)", m):  # 3
        probs.append("promete enviar a gravação")
    if re.search(r"\b(chamada|videochamada|ligação|ligar|call|\d+\s*minutos)\b", m):  # 4
        probs.append("sugere chamada ou 'X minutos'")
    if re.search(r"\b(você não assistiu|não assistiu|não viu)\b", m):  # 5
        probs.append("afirma que não assistiu")
    if re.search(r"ver(mos)? junto o que priorizar", m):  # 6
        probs.append("'ver junto o que priorizar'")
    if re.search(r"\b(vermelho|amarelo|verde|fila|ticket|sistema|monitor\w*|desengajad\w*|status|pagamento|multa"
                 r"|cancelament\w*|atras\w*|boleto\w*|cobran\w*|mensalidade\w*|parcela\w*)\b", m):  # 7
        probs.append("cita termo interno/proibido")
    if re.search(r"(?<!mentoria )\b(Como (avaliar|prescrever|acompanhar|precificar)|Técnicas de Mudança|Venda de PA"
                 r"|Precificação de PA|Produto de Plano de Acompanhamento|Precificação e Avaliação de consulta)\b", msg):  # 8, diferencia maiúscula
        probs.append("título da mentoria solto (sem 'a mentoria')")
    if re.search(r"\bvista\b", m):  # 9
        probs.append("usa 'vista' (preferir 'assistida')")
    if not msg.lstrip().startswith("Oi, [Nome]"):  # 10
        probs.append("não começa com 'Oi, [Nome]'")
    if re.search(r"(r\$\s*\d|\b\d+([.,]\d+)?\s*(mil|k)\s*(reais|por mês|/mês)|\breais\b)", m):  # 11
        probs.append("cita valor em dinheiro")
    if FALTA_A_CONFIRMAR in (entrada or "") and re.search(
            r"\b(faltou (à|a|na)\b|sua falta\b|sua ausência\b"
            r"|(?<!se )(?<!caso )você não (participou|compareceu|esteve presente|conseguiu participar|pôde participar)\b)", m):  # 12
        probs.append("afirma falta ainda não confirmada")
    return probs


def gerar(client, modelo, system, entrada, esforco):
    """Uma chamada. Devolve dict com mensagem, tokens, modelo que respondeu, segundos e motivo de parada."""
    t0 = time.time()
    if provedor(modelo) == "anthropic":
        extra = {"betas": ["server-side-fallback-2026-07-01"], "fallbacks": "default"} if modelo in COM_FALLBACK else {}
        if esforco:
            extra["output_config"] = {"effort": esforco}
        resp = client.beta.messages.create(
            model=modelo, max_tokens=MAX_TOKENS, system=system,
            messages=[{"role": "user", "content": entrada}], **extra,
        )
        recusou = resp.stop_reason == "refusal"
        texto = "" if recusou else "".join(b.text for b in resp.content if b.type == "text").strip()
        return {"mensagem": texto, "tok_e": resp.usage.input_tokens, "tok_s": resp.usage.output_tokens,
                "modelo": resp.model, "seg": time.time() - t0, "parada": resp.stop_reason}
    extra = {"reasoning_effort": esforco} if esforco else {}
    resp = client.chat.completions.create(
        model=modelo, max_completion_tokens=MAX_TOKENS,
        messages=[{"role": "system", "content": system}, {"role": "user", "content": entrada}], **extra,
    )
    ch = resp.choices[0]
    recusou = bool(getattr(ch.message, "refusal", None))
    texto = "" if recusou else (ch.message.content or "").strip()
    # completion_tokens já inclui os tokens de raciocínio, que são cobrados como saída
    return {"mensagem": texto, "tok_e": resp.usage.prompt_tokens, "tok_s": resp.usage.completion_tokens,
            "modelo": resp.model, "seg": time.time() - t0, "parada": "refusal" if recusou else ch.finish_reason}


def rodar_modelo(client, modelo, system, casos, tentativas, esforco, versao="v3"):
    preco = PRECOS.get(modelo)
    if not preco:
        print(f"Aviso: {modelo} sem preço em PRECOS; custo sai como null (tokens ficam registrados).")
    rotulo = f"{modelo}_{esforco}" if esforco else modelo
    saida = {"prompt": versao, "modelo": modelo, "rotulo": rotulo, "provedor": provedor(modelo), "esforco": esforco, "tentativas_max": tentativas,
             "gerado_em": time.strftime("%Y-%m-%d %H:%M"), "casos": []}
    total_us = 0.0
    print(f"\n=== {rotulo}")
    for c in casos:
        r = {"codigo": c["codigo"], "turma": c["turma"], "cor": c["cor"], "regra_v3": c["regra_v3"]}
        if c["regra_v3"] != "rascunho":
            r.update(mensagem="", nota=c.get("motivo_sem_ticket") or c.get("motivo_sem_rascunho"))
            saida["casos"].append(r)
            print(f"{c['codigo']}: {c['regra_v3']}")
            continue
        entrada = f"Aluno: [Nome]. Líder: [Líder].\n{c['entrada']}"
        tok_e = tok_s = 0
        seg_total = 0.0
        historico = []
        for n in range(1, tentativas + 1):
            g = gerar(client, modelo, system, entrada, esforco)
            tok_e += g["tok_e"]
            tok_s += g["tok_s"]
            seg_total += g["seg"]
            msg = g["mensagem"]
            probs = checar(msg, entrada) if msg else [f"sem mensagem (parada: {g['parada']})"]
            historico.append({"tentativa": n, "mensagem": msg, "checagens": probs})
            if not probs:
                break
        custo = (tok_e / 1e6 * preco[0] + tok_s / 1e6 * preco[1]) if preco else None
        total_us += custo or 0.0
        r.update({
            "mensagem": msg,
            "caracteres": len(msg),
            "checagens": probs,
            "falhas_na_1a_tentativa": historico[0]["checagens"],
            "tentativas_usadas": len(historico),
            "historico": historico if len(historico) > 1 else None,
            "modelo_que_respondeu": g["modelo"],
            "tokens_entrada": tok_e,
            "tokens_saida": tok_s,
            "custo_us": round(custo, 5) if preco else None,
            "segundos": round(seg_total, 1),
        })
        saida["casos"].append(r)
        custo_txt = f"US$ {custo:.5f}" if preco else f"{tok_e}+{tok_s} tokens"
        print(f"{c['codigo']}: {len(msg)} car., {seg_total:.1f}s, {custo_txt}, "
              f"tentativas {len(historico)}, checagens: {probs or 'ok'}")
    com_msg = [r for r in saida["casos"] if "tokens_entrada" in r]
    n = max(len(com_msg), 1)
    saida["resumo"] = {
        "custo_total_us": round(total_us, 5) if preco else None,
        "custo_medio_por_mensagem_us": round(total_us / n, 5) if preco else None,
        "tokens_entrada_medio": round(sum(r["tokens_entrada"] for r in com_msg) / n),
        "tokens_saida_medio": round(sum(r["tokens_saida"] for r in com_msg) / n),
        "segundos_medio": round(sum(r["segundos"] for r in com_msg) / n, 1),
        "mensagens_limpas_na_1a_tentativa": sum(1 for r in com_msg if not r["falhas_na_1a_tentativa"]),
        "mensagens_com_falha_no_final": sum(1 for r in com_msg if r["checagens"]),
        "total_mensagens": len(com_msg),
    }
    arq = AQUI / f"mensagens_{versao}_{rotulo}_saida.json"
    arq.write_text(json.dumps(saida, ensure_ascii=False, indent=2))
    print(f"Resumo {rotulo}: {saida['resumo']}")
    return saida


def comparacao_cega(resultados, versao="v3"):
    """Embaralha, por caso, qual modelo vira 'A' e qual vira 'B'. A Carol avalia sem saber."""
    rng = random.Random()
    cega, gabarito = [], {}
    codigos = [r["codigo"] for r in resultados[0]["casos"] if r["mensagem"]]
    for cod in codigos:
        por_modelo = [(s["rotulo"], next(r for r in s["casos"] if r["codigo"] == cod)) for s in resultados]
        rng.shuffle(por_modelo)
        letras = "ABCDEFG"
        cega.append({"codigo": cod, **{f"mensagem_{letras[i]}": r["mensagem"] for i, (_, r) in enumerate(por_modelo)}})
        gabarito[cod] = {letras[i]: m for i, (m, _) in enumerate(por_modelo)}
    (AQUI / f"comparacao_{versao}_cega_saida.json").write_text(json.dumps(cega, ensure_ascii=False, indent=2))
    (AQUI / f"comparacao_{versao}_gabarito_saida.json").write_text(json.dumps(gabarito, ensure_ascii=False, indent=2))
    print(f"\nComparação às cegas: evals/comparacao_{versao}_cega_saida.json (gabarito em comparacao_{versao}_gabarito_saida.json)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("modelos", nargs="*", help="ids dos modelos, ex.: os que aparecem em --listar openai")
    ap.add_argument("--tentativas", type=int, default=1, help="refaz até N vezes se falhar nas checagens (padrão 1)")
    ap.add_argument("--esforco", help="esforço de raciocínio (OpenAI: reasoning_effort; Claude: effort). "
                                      "Sem a opção: padrão do modelo na OpenAI, 'medium' no Claude")
    ap.add_argument("--prompt", default="v3", help="versão do prompt: lê evals/prompt_<versao>.md (padrão v3; ex.: v3_1)")
    ap.add_argument("--listar", choices=list(CHAVES), help="lista os modelos que a chave enxerga e sai")
    a = ap.parse_args()
    if a.listar:
        client = criar_cliente(a.listar)
        for m in sorted(m.id for m in client.models.list()):
            print(m)
        return
    if not a.modelos:
        ap.error("informe ao menos um modelo (veja --listar openai)")
    clientes = {p: criar_cliente(p) for p in {provedor(m) for m in a.modelos}}
    system = (AQUI / f"prompt_{a.prompt}.md").read_text()
    casos = json.loads((AQUI / "casos_v3.json").read_text())["casos"]
    resultados = []
    for m in a.modelos:
        esforco = a.esforco or ESFORCO_PADRAO[provedor(m)]
        resultados.append(rodar_modelo(clientes[provedor(m)], m, system, casos, a.tentativas, esforco, a.prompt))
    if len(resultados) > 1:
        comparacao_cega(resultados, a.prompt)


if __name__ == "__main__":
    main()
