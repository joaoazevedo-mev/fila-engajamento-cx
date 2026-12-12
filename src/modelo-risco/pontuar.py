"""Pontua os alunos do dia com o modelo congelado e gera o SQL de carga no Supabase.

So Python padrao (roda com o python3 do macOS):
  python3 -I pontuar.py modelo_v1.json AAAA-MM-DD saida.sql extracao.json [mais paginas...]

Nao muda ticket nenhum: so grava em public.risco_modelo_diario (modo paralelo).
"""
import json
import math
import sys

import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # roda com python3 -I
import variaveis as V  # noqa: E402


def probabilidade(modelo, x):
    z = modelo['intercepto']
    for k, mu, sd, b in zip(modelo['variaveis'], modelo['media'], modelo['escala'], modelo['coef']):
        v = float(x[k])
        if k not in modelo['sem_log']:
            v = math.log1p(max(v, 0.0))
        z += b * (v - mu) / sd
    return 1.0 / (1.0 + math.exp(-z))


def _txt(s):
    return "'" + str(s).replace("'", "''") + "'"


def main():
    caminho_modelo, data_ref, saida = sys.argv[1], sys.argv[2], sys.argv[3]
    modelo = json.load(open(caminho_modelo))
    alunos = V.ler_extracao(sys.argv[4:])
    t = V.dia(data_ref)
    dados_ate = max((A['dados_ate'] for A in alunos.values() if A['dados_ate'] is not None), default=None)
    linhas, fora = [], {}
    for uid, A in alunos.items():
        motivo = V.elegivel(A, t)
        if motivo:
            fora[motivo] = fora.get(motivo, 0) + 1
            continue
        x = V.variaveis(A, t)
        p = probabilidade(modelo, x)
        linhas.append((uid, p, x))
    if not linhas:
        sys.exit('nenhum aluno elegivel: confira a extracao e a data')
    dados_ate_txt = (V.BASE.fromordinal(V.BASE.toordinal() + dados_ate)).isoformat() if dados_ate is not None else None
    vals = []
    for uid, p, x in linhas:
        vals.append('(' + ', '.join([
            _txt(data_ref), _txt(uid), _txt(modelo['versao']), f'{p:.6f}', str(int(x['di'])),
            _txt(dados_ate_txt) if dados_ate_txt else 'null',
        ]) + ')')
    sql = ('insert into public.risco_modelo_diario\n'
           '  (data_ref, user_id, modelo_versao, prob, dias_parado, dados_ate)\nvalues\n  '
           + ',\n  '.join(vals) +
           '\non conflict (data_ref, user_id, modelo_versao) do update set\n'
           '  prob = excluded.prob, dias_parado = excluded.dias_parado, dados_ate = excluded.dados_ate, gravado_em = now();\n')
    open(saida, 'w').write(sql)
    altos = sum(1 for _, p, _ in linhas if p >= 0.30)
    print(json.dumps(dict(data_ref=data_ref, dados_ate=dados_ate_txt, pontuados=len(linhas), fora=fora,
                          prob_media=round(sum(p for _, p, _ in linhas) / len(linhas), 4), prob_30mais=altos,
                          tamanho_sql_kb=round(len(sql) / 1024, 1)), ensure_ascii=False))


if __name__ == '__main__':
    main()
