"""Treina e congela o modelo de risco de pausa longa (regressao logistica, so atividade na LearnWorlds).

Pergunta: aluno MevClinic nos primeiros 11 meses, com menos de 30 dias parado na segunda-feira t,
fica os 30 dias seguintes sem nenhum dia ativo?

Uso (precisa de scikit-learn; o resto do projeto nao):
  uv run --python 3.12 --with scikit-learn python -I treinar.py modelo_v1.json extracao_p1.json [extracao_p2.json ...]

A extracao e o resultado de extrair.sql com a janela de treino (ver README). Nao commitar extracoes.
"""
import datetime as dt
import json
import math
import sys

import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import average_precision_score, roc_auc_score
from sklearn.preprocessing import StandardScaler

import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # roda com python3 -I
import variaveis as V  # noqa: E402

T0 = V.dia('2024-10-07')            # 90 dias depois do inicio do dado de acesso no lake
T_FIM = V.dia('2026-10-26')         # ultimo rotulo fecha em 24/11/2026, antes da fila contatar (26/11)
CORTE_VALIDACAO = V.dia('2026-02-23')
INICIO_TESTE = V.dia('2026-04-06')
C = 0.1
VERSAO = 'pausa30-logit-v1'


def base(alunos):
    X, y, t_, u_ = [], [], [], []
    for uid, A in alunos.items():
        for t in range(T0, T_FIM + 1, 7):
            if V.elegivel(A, t) is None:
                x = V.variaveis(A, t)
                X.append([x[k] for k in V.VARIAVEIS]); y.append(V.rotulo(A, t)); t_.append(t); u_.append(uid)
    return np.array(X, float), np.array(y), np.array(t_), np.array(u_)


def transforma(X):
    X = X.copy()
    for i, k in enumerate(V.VARIAVEIS):
        if k not in V.SEM_LOG:
            X[:, i] = np.log1p(np.clip(X[:, i], 0, None))
    return X


def ajusta(X, y):
    s = StandardScaler().fit(transforma(X))
    m = LogisticRegression(C=C, max_iter=5000).fit(s.transform(transforma(X)), y)
    return s, m


def main():
    saida, extracoes = sys.argv[1], sys.argv[2:]
    alunos = V.ler_extracao(extracoes)
    X, y, t, u = base(alunos)
    print(f'base: {len(y)} linhas, {len(set(u))} alunos, {len(set(t))} semanas, taxa {y.mean():.3f}')

    # validacao fora do tempo, igual ao teste de 08/12/2026
    tr, te = t <= CORTE_VALIDACAO, t >= INICIO_TESTE
    s, m = ajusta(X[tr], y[tr])
    p = m.predict_proba(s.transform(transforma(X[te])))[:, 1]
    di = X[te, V.VARIAVEIS.index('di')]
    val = dict(auc_modelo=roc_auc_score(y[te], p), auc_regra_dias_parado=roc_auc_score(y[te], di),
               ap_modelo=average_precision_score(y[te], p), linhas_teste=int(te.sum()), taxa_teste=float(y[te].mean()))
    print('validacao (treino ate 23/02/2026, teste 06/04 a 26/10/2026):', {k: round(v, 3) for k, v in val.items()})

    # modelo final: todo o historico antes da fila
    s, m = ajusta(X, y)
    modelo = dict(
        versao=VERSAO, treinado_em=dt.date.today().isoformat(),
        pergunta='Aluno MevClinic nos primeiros 330 dias, com menos de 30 dias parado: fica os 30 dias seguintes sem nenhum dia ativo?',
        dominio=dict(janela_clinic_dias=V.JANELA_CLINIC, dias_parado_max=29),
        dados_treino=dict(inicio='2024-10-07', fim='2026-10-26', linhas=int(len(y)), alunos=len(set(u)), taxa=float(y.mean())),
        validacao=val,
        variaveis=V.VARIAVEIS, sem_log=sorted(V.SEM_LOG),
        media=s.mean_.tolist(), escala=s.scale_.tolist(),
        coef=m.coef_[0].tolist(), intercepto=float(m.intercept_[0]), C=C)
    json.dump(modelo, open(saida, 'w'), indent=1, ensure_ascii=False)
    # confere que a conta em Python puro (pontuar.py) da o mesmo que o scikit-learn
    from pontuar import probabilidade
    p_sk = m.predict_proba(s.transform(transforma(X[:500])))[:, 1]
    p_py = [probabilidade(modelo, dict(zip(V.VARIAVEIS, row))) for row in X[:500]]
    assert max(abs(a - b) for a, b in zip(p_sk, p_py)) < 1e-9
    print('modelo salvo em', saida, '| conta em Python puro confere com o scikit-learn')


if __name__ == '__main__':
    main()
