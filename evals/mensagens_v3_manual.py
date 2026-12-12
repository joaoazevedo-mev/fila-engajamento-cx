"""Mensagens v3 escritas no Claude Code (Claude Opus 5.5), seguindo evals/prompt_v3.md e só a entrada de
evals/casos_v3.json, sem a API. Roda as mesmas checagens do gerar_v3.py e grava evals/mensagens_v3_saida.json.

  uv run --python 3.12 python evals/mensagens_v3_manual.py
"""
import json
import time
from pathlib import Path

from gerar_v3 import checar

AQUI = Path(__file__).parent
L = "https://aulas.mevbrasil.com.br/"

MSG = {
    "A1": f"Oi, [Nome], tudo bem? Aqui é a [Líder], da turma 67. Senti sua falta nas últimas semanas e queria saber como você está. Você contou no seu perfil que busca mais segurança clínica, e as gravações da mentoria Como avaliar e da mentoria Como prescrever ajudam muito nisso. Que tal escolher uma delas para assistir esta semana? Estão em {L}. E se tiver algo atrapalhando, me conta.",
    "A2": f"Oi, [Nome], tudo bem? Aqui é a [Líder], da turma 67. Notei que ainda não deu para você participar das mentorias e quis te procurar. Você contou no seu perfil que quer transformar consultas pontuais em acompanhamento, e a mentoria Como acompanhar, em 03/12, é exatamente sobre isso. Tem algo atrapalhando, seja horário ou rotina? Me conta que a gente acha um jeito de você retomar.",
    "A3": f"Oi, [Nome], tudo bem? Aqui é a [Líder], da turma 67. Que bom ter você na mentoria Como avaliar! Na mentoria Como prescrever, em 17/11, senti sua falta. Se ainda não deu para assistir, a gravação está na plataforma: {L}. Você contou que quer mais adesão dos pacientes, e a mentoria Como acompanhar, em 03/12, conversa direto com isso. Consegue assistir à gravação esta semana?",
    "A4": f"Oi, [Nome], como você está? Aqui é a [Líder], da turma 67. Senti sua falta na mentoria Como avaliar e na mentoria Como prescrever. As gravações das duas estão na plataforma, em {L}, e ajudam a entender melhor o método, que você contou ser uma prioridade. Se já assistiu a alguma delas, me avisa! Qual você acha que consegue assistir primeiro?",
    "D2": f"Oi, [Nome]! Aqui é a [Líder], da turma 67. Senti sua falta na mentoria Como prescrever, em 17/11. Tudo bem por aí? Se ainda não deu para assistir, a gravação está na plataforma: {L}. Ela prepara o terreno para a mentoria Como acompanhar, em 03/12, que conversa direto com a montagem do plano de acompanhamento que você quer aprender. Conto com você lá?",
    "D3": f"Oi, [Nome], tudo bem? Aqui é a [Líder], da turma 67. Senti sua falta na mentoria Como prescrever, em 17/11. Vi que você está em dia com as aulas, que ótimo! Se ainda não deu para assistir à gravação da mentoria, ela está na plataforma: {L}. Assim você fecha esse módulo antes da mentoria Como acompanhar, em 03/12. Consegue assistir esta semana?",
    "D4": f"Oi, [Nome], tudo bem? Aqui é a [Líder], da turma 67. Senti sua falta na mentoria Como prescrever, em 17/11. Se ainda não deu para assistir, a gravação está na plataforma: {L}. Você contou que já faz acompanhamento e quer estruturar e cobrar por ele, e a mentoria Como acompanhar, em 03/12, conversa bem com isso. Consegue assistir à gravação antes dela?",
    "D5": f"Oi, [Nome], como você está? Aqui é a [Líder], da turma 67. Faz um tempinho que não nos falamos e queria saber se está tudo bem por aí. Se a rotina apertou, tudo certo: dá para retomar aos poucos, um conteúdo de cada vez. Que tal começar pela primeira aula do Módulo 1 esta semana, em {L}? E se tiver algo atrapalhando, me conta que eu te ajudo.",
    "D6": f"Oi, [Nome], tudo bem? Aqui é a [Líder], da turma 67. Vi que você está firme nos estudos, que bom! Notei que as mentorias ao vivo ainda não encaixaram na sua agenda. O horário tem atrapalhado? As gravações da mentoria Como avaliar e da mentoria Como prescrever estão em {L}, caso ainda não tenha assistido. E a mentoria Como acompanhar, em 03/12, fala do plano que você quer estruturar. Te espero lá?",
    "D7": f"Oi, [Nome], tudo bem? Aqui é a [Líder], da turma 68. Amanhã, 24/11, temos a mentoria Como avaliar! Se der, vale concluir as aulas do Módulo 2 antes, para aproveitar melhor a discussão: {L}. Você contou que quer estruturar seu plano de acompanhamento, e uma boa avaliação é o começo dele. Consegue adiantar algumas aulas hoje?",
    "D8": f"Oi, [Nome], tudo bem? Aqui é a [Líder], da turma 67. Senti sua falta na mentoria Como prescrever, em 17/11. Se ainda não deu para assistir, a gravação está na plataforma: {L}. Você contou que quer melhorar sua consulta e se diferenciar, e prescrever bem é parte central disso. Assim você chega com tudo na mentoria Como acompanhar, em 03/12. Consegue assistir esta semana?",
    "E1": f"Oi, [Nome], tudo bem? Aqui é a [Líder], da turma 68. Amanhã, 24/11, temos a mentoria Como avaliar! Se der, vale concluir as aulas do Módulo 2 antes, para aproveitar melhor a discussão: {L}. Você contou que manter a constância é um desafio, então uma ou duas aulas hoje já ajudam bastante. Te espero lá!",
    "E2": f"Oi, [Nome]! Aqui é a [Líder], da turma 68. Passando para lembrar da mentoria Como avaliar, amanhã, 24/11. Se conseguir, vale começar as aulas do Módulo 2 hoje, para chegar com a base: {L}. Você contou que quer estruturar seu plano de acompanhamento, e uma boa avaliação é o primeiro passo dele. Consegue dar uma olhada hoje?",
    "R1": f"Oi, [Nome], tudo bem? Aqui é a [Líder], do MevClinic, e vou acompanhar a sua turma, que começa em 18/01/2027. Se quiser adiantar, é só completar os passos do onboarding na plataforma que as aulas teóricas são liberadas: {L}. Tem interesse em começar por aí? Se travar em algum passo, me chama por aqui.",
    "R3": f"Oi, [Nome], tudo bem? Aqui é a [Líder], e vou acompanhar a sua turma do MevClinic. A abertura é na segunda, 30/11! Para chegar com tudo pronto, vale entrar na plataforma e completar os passos do onboarding, que liberam o conteúdo: {L}. Consegue fazer isso esta semana? Se tiver qualquer dificuldade com o acesso, me avisa que resolvo com você.",
    "R4": f"Oi, [Nome], tudo bem? Aqui é a [Líder], do MevClinic. Sua turma começa em 15/03/2027 e, como seu onboarding está concluído, as aulas teóricas já estão abertas em {L}. Você contou que quer montar seu plano de acompanhamento e saber precificar, e dá para ir construindo essa base com calma. Tem interesse em começar agora ou prefere esperar a turma?",
}


def main():
    casos = json.loads((AQUI / "casos_v3.json").read_text())["casos"]
    saida = {"modelo": "claude-opus-5-5 no Claude Code (sem API: sem custo/tempo por chamada)",
             "prompt": "evals/prompt_v3.md", "gerado_em": time.strftime("%Y-%m-%d %H:%M"), "casos": []}
    for c in casos:
        r = {"codigo": c["codigo"], "turma": c["turma"], "cor": c["cor"], "regra_v3": c["regra_v3"]}
        if c["regra_v3"] != "rascunho":
            r.update(mensagem="", nota=c.get("motivo_sem_ticket") or c.get("motivo_sem_rascunho"))
        else:
            m = MSG[c["codigo"]]
            r.update(mensagem=m, caracteres=len(m), checagens=checar(m, c["entrada"]))
        saida["casos"].append(r)
        print(f'{c["codigo"]:3} {r.get("caracteres", "-"):>4}  {r.get("checagens", r.get("nota"))}')
    (AQUI / "mensagens_v3_saida.json").write_text(json.dumps(saida, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
