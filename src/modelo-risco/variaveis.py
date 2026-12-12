"""Variaveis do modelo de risco de pausa longa (so Python padrao, sem numpy).

Um aluno, um dia t: tudo usa so dias < t. Dias contados a partir de 2024-01-01 (dia 0).
A mesma funcao serve ao treino (treinar.py) e a pontuacao diaria (pontuar.py).
"""
import datetime as dt
import json
from bisect import bisect_left
from statistics import median

BASE = dt.date(2024, 1, 1)
JANELA_CLINIC = 330          # dominio do modelo: primeiros ~11 meses no MevClinic (depois disso, parar e fim de formacao)

# ordem fixa das variaveis do modelo v1
VARIAVEIS = ['di', 'nunca_ativo', 'a7', 'a14', 'a30', 'a60', 'a90', 'a_total', 'a_15_28', 'a_31_60', 'ev30',
             'ev_dia30', 'lg30', 'vis30', 'comp30', 'comp_total', 'live60', 'dias_ult_live', 'dias_clinic',
             'dias_cadastro', 'legado', 'gaps14_ant', 'gaps30_ant', 'gap_max_ant', 'gap_med_rec', 'ritmo',
             'razao_30', 'mes']
SEM_LOG = {'mes', 'ritmo'}   # as outras entram como log(1 + x)


def dia(d):
    if isinstance(d, str):
        d = dt.date.fromisoformat(d)
    return (d - BASE).days


def _ints(s):
    return [int(x) for x in s.split(',')] if s else []


def ler_extracao(caminhos):
    """Le o JSON do Athena ({columns, rows}) gerado por extrair.sql. Aceita varias paginas."""
    alunos = {}
    for c in caminhos:
        j = json.load(open(c))
        for r in j['rows']:
            u = dict(zip(j['columns'], r))
            vis = {}
            for x in (u['visit_days'] or '').split(','):
                if x:
                    a, b = x.split(':')
                    vis[int(a)] = int(b)
            act = _ints(u['act_days'])
            ev, lg = _ints(u['act_events']), _ints(u['act_logins'])
            cum_ev, cum_lg = [0], [0]
            for a, b in zip(ev, lg):
                cum_ev.append(cum_ev[-1] + a)
                cum_lg.append(cum_lg[-1] + b)
            vis_d = sorted(vis)
            vis_cum = [0]
            for d in vis_d:
                vis_cum.append(vis_cum[-1] + vis[d])
            alunos[u['user_id']] = dict(
                reg=int(u['reg_day']), clinic=int(u['clinic_day']),
                susp=int(u['suspend_day']) if u['suspend_day'] else None,
                act=act, cum_ev=cum_ev, cum_lg=cum_lg, vis_d=vis_d, vis_cum=vis_cum,
                comp=sorted(_ints(u['complete_days'])), live=sorted(_ints(u['live_days'])),
                dados_ate=int(u['dados_ate']) if u.get('dados_ate') else None)
    return alunos


def _c(lst, a, b):
    return bisect_left(lst, b) - bisect_left(lst, a)


def elegivel(A, t):
    """None se o aluno entra no modelo no dia t; senao o motivo de ficar fora."""
    if A['clinic'] >= t:
        return 'ainda_nao_entrou'
    if t - A['clinic'] > JANELA_CLINIC:
        return 'fora_da_janela_11_meses'
    if A['susp'] is not None and A['susp'] < t:
        return 'suspenso'
    if dias_parado(A, t) >= 30:
        return '30_dias_ou_mais'
    return None


def dias_parado(A, t):
    k = bisect_left(A['act'], t)
    return t - A['act'][k - 1] if k else t - A['clinic']


def variaveis(A, t):
    act = A['act']
    k = bisect_left(act, t)
    def a(n): return _c(act, t - n, t)
    def soma(cum, n):
        return cum[k] - cum[bisect_left(act, t - n)]
    def vis(n):
        return A['vis_cum'][bisect_left(A['vis_d'], t)] - A['vis_cum'][bisect_left(A['vis_d'], t - n)]
    g_prev = [act[i + 1] - act[i] for i in range(max(k - 1, 0))]
    lv = A['live']
    kl = bisect_left(lv, t)
    x = dict(
        di=dias_parado(A, t), nunca_ativo=int(k == 0),
        a7=a(7), a14=a(14), a30=a(30), a60=a(60), a90=a(90), a_total=k,
        a_15_28=_c(act, t - 28, t - 14), a_31_60=_c(act, t - 60, t - 30),
        ev30=soma(A['cum_ev'], 30), lg30=soma(A['cum_lg'], 30), vis30=vis(30),
        comp30=_c(A['comp'], t - 30, t), comp_total=_c(A['comp'], -10 ** 6, t),
        live60=_c(lv, t - 60, t), dias_ult_live=(t - lv[kl - 1]) if kl else 999,
        dias_clinic=t - A['clinic'], dias_cadastro=t - A['reg'], legado=int(A['clinic'] - A['reg'] > 60),
        gaps14_ant=sum(1 for g in g_prev if g >= 15), gaps30_ant=sum(1 for g in g_prev if g >= 31),
        gap_max_ant=max(g_prev) if g_prev else 0,
        gap_med_rec=float(median(g_prev[-10:])) if g_prev else 0.0,
        mes=(BASE + dt.timedelta(days=t)).month)
    x['ev_dia30'] = x['ev30'] / max(x['a30'], 1)
    x['ritmo'] = x['a14'] - x['a_15_28']
    x['razao_30'] = x['a30'] / (x['a_31_60'] + 1)
    return x


def rotulo(A, t):
    """1 se nao ha nenhum dia ativo em [t, t+29]."""
    return int(_c(A['act'], t, t + 30) == 0)
