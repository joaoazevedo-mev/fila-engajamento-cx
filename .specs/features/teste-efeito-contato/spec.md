# Teste do efeito do contato Specification

> Spec novo (08/12/2026), no formato da skill `tlc-spec-driven`. Ainda não foi aprovado nem passou pelo `validate_spec.py`. Os números vêm de simulações com os dados do lake (taxas de 06/04 a 26/10/2026, antes de a fila contatar alguém; curva de pausas das turmas que começaram desde out/2024) e das tabelas `tickets`, `sinais_diarios` e `turmas_notion` em 08/12. Atualizado em 08/12 com a decisão do João sobre a população. Os scripts ficaram fora do repositório porque leem dados de aluno.

## Problem Statement

A fila mede se a líder fez o contato, mas não se o contato traz o aluno de volta. Hoje todo aluno que bate 14 dias parado recebe contato. Sem um grupo que receba o contato mais tarde, não dá para separar quem voltou por causa da mensagem de quem voltaria de qualquer jeito. Antes da fila, 33% dos alunos que chegavam a 14 dias parados voltavam a estudar em 7 dias e 54% em 14 dias, sem contar login. Uma volta depois do contato, portanto, não prova nada.

O modelo de risco em paralelo ([`src/modelo-risco/`](../../../src/modelo-risco/README.md)) piora o problema em vez de resolvê-lo. Ele diz quem vai parar, não quem volta por causa do contato. Se o contato não funciona, antecipar o contato para quem tem nota alta só gasta o tempo das líderes mais cedo.

## Goals

- [ ] Saber, com intervalo de confiança, quantos pontos percentuais o contato do amarelo de 14 dias acrescenta à volta do aluno em 7 dias.
- [ ] Decidir com esse número se vale ligar o modelo de risco na fila (contato antes dos 14 dias) ou mudar o tempo das líderes para outros sinais.
- [ ] Nenhum aluno fica sem contato por causa do teste: o grupo de comparação recebe o mesmo contato, 7 dias depois.

## Out of Scope

| Feature | Reason |
| --- | --- |
| Grupo sem nenhum contato | Daria mais poder ao teste, mas deixa aluno parado sem atendimento. Só se volta a falar nisso se o teste de atraso não for viável. |
| Teste com vermelho (30 dias, risco de entrada, dois sinais) | O risco é alto demais para segurar o contato. |
| Teste de texto ou canal da mensagem | É outra pergunta (qual contato funciona melhor), e fica para depois de saber se o contato funciona. |
| Modelo de uplift (quem o contato traz de volta) | Precisa do resultado deste teste como dado de treino. |
| Contato antecipado pelo modelo na fila | É a fase 2, condicionada ao resultado ("Fase 2" abaixo). |

---

## Assumptions & Open Questions

| Assumption / decision | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Desenho | Sorteio por aluno entre **contato normal** (ticket amarelo aos 14 dias, como hoje) e **contato adiado** (o ticket do amarelo de 14 dias só abre aos 21 dias, se o aluno continuar parado). | É o menor custo que ainda mede o efeito: todos recebem contato, e a diferença na volta em 7 dias entre os grupos é o efeito do contato. | n |
| Quem entra | Alunos cujo **único** motivo do ticket seria `inativo_14d`. Se aparecer outro sinal (falta na mentoria, onboarding, 30 dias), o ticket abre normalmente, e o aluno continua contado no grupo sorteado. | Mexe só no amarelo de inatividade e não segura nenhum vermelho. | n |
| **População do teste** | Todas as turmas com até 11 meses de Clinic, se for viável. Começa com as turmas NCL, que já estão na fila, e inclui as turmas antigas do MevClinic quando os dois pré-requisitos abaixo estiverem resolvidos. Sem eles, o teste roda só nas NCL e leva uns 3 meses a mais. | Preferência do João (08/12): "se der pra rodar em todas as turmas, é melhor ainda". As turmas antigas encurtam o teste em ~3 meses ("Tamanho e duração"). | y |
| Pré-requisito 1: turmas antigas na fila | A fila hoje só conhece as turmas NCL: `turmas_notion` só tem NCL, e `cx_v1.seed_cx_turma_curso_learnworlds` só mapeia NCL67 a NCL69. Incluir as turmas antigas exige carregá-las do Notion com a líder, mapear os cursos delas na LearnWorlds e decidir se recebem só o amarelo de inatividade ou todos os sinais. | Os ~320 alunos das turmas antigas que estão nos primeiros 11 meses não aparecem em `sinais_diarios`. | n |
| Pré-requisito 2: tempo das líderes | Com as turmas antigas, entram ~20 contatos a mais por semana no começo de 2027. É mais que a fila inteira de hoje (~17 tickets por semana). | O CX tem ~4 h por semana para engajamento. Se o tempo não couber, o teste fica só nas NCL. | n |
| Unidade do sorteio | O aluno. Um sorteio fixo por `user_id`, que vale para todas as pausas dele durante o teste. A análise conta cada pausa, com erro padrão agrupado por aluno. | Se o braço fosse sorteado a cada pausa, o mesmo aluno poderia receber contato numa pausa e não na outra, e o efeito de uma pausa vazaria para a seguinte. A volta em 7 dias quase não se repete entre as pausas do mesmo aluno (correlação 0,02 em 5.305 pausas de 1.202 alunos), então contar pausas quase não perde precisão. | n |
| Desfecho principal | Voltou a estudar em até 7 dias a partir do dia 14. Dia de estudo = dia com alguma ação do aluno além do login (`student_events > logins` em `fct_learnworlds_access_daily`). | É a janela em que os grupos se diferenciam (um teve contato, o outro não). Login não conta porque o próprio contato pode gerar um login sem estudo. O lake não tem evento por aula: na prática, "ação além do login" é quase sempre abrir um curso (`visit_course`). | n |
| Quando o aluno entra no teste | No dia em que a fila marca 14 dias parado, com a mesma conta da fila. | A conta da fila **conta login**: em 08/12, os dias parados de `sinais_diarios` bateram com os do lake com login nos 54 alunos em comum, ao contrário do que diz `docs/regras-v1.md` ("login não conta"). O teste segue a fila como ela é; a diferença entre a regra escrita e a fila fica para outra decisão. | n |
| Desfechos secundários | Ficou 30 dias seguidos parado; voltou em até 14 dias; pediu cancelamento em até 90 dias. | Mostram se o efeito dura ou só antecipa uma volta que aconteceria de qualquer jeito. Cancelamento tem pouco poder e será só descritivo. | n |
| A líder sabe o braço? | Não. O sorteio fica numa tabela que o app não lê. A líder só vê o ticket quando ele abre. | Evita que a líder trate diferente quem está no teste. | n |
| Uso do modelo de risco | A nota do dia do sorteio entra como covariável na análise (ajuste), não na escolha de quem entra. | Reduz a variância do estimador sem mudar o desenho. | n |
| Recesso | O teste não roda de 22/12/2026 a 04/01/2027. O início mais cedo possível é 05/01/2027. | A fila fica desligada no recesso. | y |

---

## Tamanho e duração

Teste bicaudal, α = 5%, poder 80%. Base: 33,3% voltam a estudar em 7 dias sem contato (1.293 pausas de 14 dias de 06/04 a 26/10/2026, alunos com até 330 dias de Clinic, pausa contada como na fila e volta sem login). Com login, seriam 36,1%. De out/2024 a out/2026, 35,4%. Com a pausa também contada sem login (abr–out/2026), 34,8%. A definição muda pouco o tamanho do teste.

Projeção com início em 05/01/2027 (contagem de pausas, os dois grupos somados):

| Efeito a detectar (volta em 7 dias) | Pausas no teste | Só turmas NCL (a fila crescendo) | NCL + turmas antigas |
| --- | --- | --- | --- |
| +15 p.p. (33% → 48%) | ~360 (168 por grupo) | ~25 semanas (fim de junho/2027) | ~14 semanas (meados de abril/2027) |
| +10 p.p. (33% → 43%) | ~790 (370 por grupo) | ~44 semanas (início de novembro/2027) | ~31 semanas (início de agosto/2027) |
| +8 p.p. (33% → 41%) | ~1.220 (573 por grupo) | mais de 1 ano | ~49 semanas (meados de dezembro/2027) |

Como a projeção foi feita:
- **Pausas por aluno:** nas turmas que completaram 330 dias de Clinic (675 alunos, out/2024 em diante), 99% tiveram pelo menos uma pausa de 14 dias, e a média foi de ~5 pausas por aluno. A curva por dia de Clinic veio dessas turmas.
- **Turmas NCL:** as que já existem (67 alunos em 08/12) e as 15 do calendário de `turmas_notion` até novembro de 2027, com 20 alunos cada (a média de NCL67 a NCL69).
- **Turmas antigas:** os ~320 alunos que estão hoje nos primeiros 11 meses. Eles saem da janela até setembro de 2027, por isso o ganho fica concentrado no primeiro semestre.
- **Só o amarelo de inatividade:** 80% das pausas, a proporção dos tickets de novembro (12 só com `inativo_14d` contra 3 com outro motivo).
- **Limites:** "estudo" no lake é abrir um curso, não assistir aula. O progresso por aula (`lw_progresso_aula`) só guarda a foto do dia, então não dá para conferir essa aproximação com o histórico (ver Edge Cases). O tamanho das turmas futuras é um palpite; a fila real abriu só ~2,4 tickets de inatividade por semana em novembro, quando tinha 2 turmas novas.

**Leitura:** dá para detectar um efeito de 10 p.p. ou mais em 2027. Com as turmas antigas, o resultado sai ~3 meses antes. Um efeito menor que ~8 p.p. não vai aparecer em menos de um ano em nenhum cenário. Antes de começar, fixar o número de pausas e a data da análise.

---

## User Stories

### P1: Sorteio fixo por aluno ⭐ MVP

**User Story**: Como dono do processo, quero que cada aluno elegível tenha um braço sorteado antes de qualquer ticket, para que ninguém escolha quem entra em cada grupo.

**Why P1**: Sem sorteio não há comparação justa.

**Acceptance Criteria**:

1. WHEN um aluno da população do teste aparece pela primeira vez na carga THEN o sistema SHALL gravar `user_id`, `braco` (`normal` ou `adiado`), `sorteado_em` e `versao_teste` numa tabela própria.
2. The sorteio SHALL ser determinístico (hash do `user_id` com um sal fixo da versão), para que rodar a carga de novo não troque o braço.
3. IF o aluno já tem braço gravado THEN o sistema SHALL NOT sortear de novo.
4. The tabela do sorteio SHALL ter RLS, `revoke` para `anon` e `authenticated` e acesso só pelo `service_role` ([AD-002](../../STATE.md)).

**Independent Test**: Rodar o sorteio duas vezes sobre a mesma lista: os braços são iguais e a proporção fica perto de 50/50.

---

### P1: Ticket adiado só para o amarelo de inatividade ⭐ MVP

**User Story**: Como líder, quero que o teste só mude quando o ticket de inatividade abre, para que nenhum outro sinal fique sem atendimento.

**Why P1**: É o que mantém o risco do teste baixo.

**Acceptance Criteria**:

1. WHEN um aluno do braço `adiado` bate 14 dias parado e o único motivo é `inativo_14d` THEN `processar_carga` SHALL NOT abrir o ticket naquele dia e SHALL registrar a exposição (data, `user_id`, braço, dias parado).
2. WHEN o mesmo aluno chega a 21 dias parado THEN `processar_carga` SHALL abrir o ticket amarelo de inatividade, com o prazo normal.
3. IF aparece outro motivo enquanto o ticket está segurado THEN `processar_carga` SHALL abrir o ticket na hora, com a cor e os motivos normais.
4. IF o aluno volta a estudar antes dos 21 dias THEN o sistema SHALL NOT abrir o ticket de inatividade.
5. WHEN um aluno do braço `normal` bate 14 dias THEN o ticket SHALL abrir como hoje, e a exposição SHALL ser registrada do mesmo jeito.
6. The regra dos 30 dias (vermelho) SHALL continuar igual nos dois braços.

**Independent Test**: Num banco de teste, um aluno `adiado` com 14 dias e só `inativo_14d` não ganha ticket; com 21 dias ganha; com 15 dias e uma falta na mentoria ganha na hora.

---

### P1: Análise pré-registrada ⭐ MVP

**User Story**: Como dono do processo, quero a análise escrita antes de começar, para não escolher depois o número que agrada.

**Why P1**: Com poucos alunos, olhar os dados toda semana e parar no dia bom inventa efeito.

**Acceptance Criteria**:

1. The análise principal SHALL comparar a volta em 7 dias entre os braços, por intenção de tratar (pelo braço sorteado, tenha o contato acontecido ou não), com erro padrão agrupado por aluno e ajuste pela nota do modelo de risco no dia 14.
2. The análise SHALL ser feita uma vez, quando o número de alunos por grupo definido no início for atingido.
3. WHILE o teste roda, the relatório mensal SHALL mostrar só o número de alunos por braço e, no braço `adiado`, quantos chegaram a 30 dias parados. A taxa de volta por braço não aparece.
4. IF a taxa de 30 dias parados no braço `adiado` passar a do braço `normal` em mais de 15 p.p., com pelo menos 50 alunos por braço, THEN o teste SHALL parar e todos voltam à regra normal.

**Independent Test**: O script de análise roda sobre dados simulados com efeito conhecido (por exemplo, +12 p.p.) e devolve esse efeito dentro do intervalo de confiança.

---

### P2: Fase 2, contato antecipado pelo modelo

**User Story**: Como dono do processo, quero testar o contato antes dos 14 dias para os alunos com nota alta, mas só se a fase 1 mostrar que o contato funciona.

**Why P2**: Se o contato não traz o aluno de volta, antecipá-lo não adianta.

**Acceptance Criteria**:

1. IF o efeito da fase 1 tem limite inferior do intervalo de confiança acima de zero THEN a fase 2 SHALL ser especificada num spec próprio.
2. The fase 2 SHALL usar o mesmo desenho: sorteio por aluno entre contato no dia em que a nota passa do limite (entre 5 e 13 dias parado) e contato normal aos 14 dias.

**Independent Test**: Não se aplica até a fase 1 terminar.

**Números para a fase 2** (todas as turmas com até 11 meses, abril a outubro de 2026; o modelo foi treinado com esse período, então as taxas estão um pouco otimistas):

| Limite da nota | Pausas por semana | Ficam 30 dias parados | Voltariam antes dos 14 dias sem contato | Semanas para +10 p.p. |
| --- | --- | --- | --- | --- |
| 0,25 | 21,8 | 30% | 28% | ~27 |
| 0,30 | 13,1 | 38% | 26% | ~53 |
| 0,40 | 5,4 | 45% | 19% | ~140 |

Mesmo com a população inteira, a fase 2 só fica viável com limite baixo (0,25), e aí um quarto dos contatos antecipados vai para alunos que voltariam sozinhos.

---

## Edge Cases

- IF o aluno está silenciado (`silenciamentos`) THEN nenhum ticket abre, como hoje, e a exposição SHALL ser registrada com o motivo, para não sumir da análise.
- IF o aluno é suspenso ou cancela durante o teste THEN ele SHALL continuar na análise pelo braço sorteado, com o desfecho "não voltou".
- IF o aluno muda de turma THEN o braço SHALL continuar o mesmo.
- IF a carga do dia falha THEN o dia SHALL ficar sem exposição registrada, e o ticket do braço `normal` abre no dia seguinte, como hoje.
- IF o desfecho precisar ser conferido com o progresso real THEN o pipeline SHALL guardar, por aluno e dia, se o progresso por aula mudou. Hoje `lw_progresso_aula` só tem a foto do dia (75 alunos em 08/12), e a do dia anterior se perde.
- IF a líder contata por conta própria um aluno do braço `adiado` (porque o conhece, por exemplo) THEN o contato SHALL ser registrado normalmente, e a análise SHALL continuar por intenção de tratar.

---

## Requirement Traceability

| Requirement ID | Story | Phase | Status |
| --- | --- | --- | --- |
| TCON-01 | P1: Sorteio fixo, critérios 1 a 4 | Banco (tabela do sorteio) | Pending |
| TCON-02 | P1: Ticket adiado, critérios 1 a 6 | Banco (`processar_carga`) | Pending |
| TCON-03 | P1: Análise pré-registrada, critérios 1 e 2 | Script de análise (Athena + Supabase) | Pending |
| TCON-04 | P1: Análise pré-registrada, critérios 3 e 4 | Relatório mensal | Pending |
| TCON-05 | P2: Fase 2 | Spec próprio | Pending |

**Coverage:** 5 requisitos, nenhum construído. A taxa base sem login foi refeita em 08/12 (33,3%). Antes de construir: (1) guardar o histórico do progresso por aula, para conferir o desfecho; (2) confirmar com o dono do `processar_carga` onde entra a regra de segurar o ticket; (3) decidir com a Carol se as turmas antigas entram na fila e se cabem no tempo das líderes.

---

## Complemento sem custo: diferença de descontinuidades

Enquanto a população não é decidida, uma análise com os dados que já existem dá uma primeira pista, sem segurar nenhum contato. Antes da fila, a chance de um aluno voltar em cada dia de pausa (dia 10, 11, … 20) segue uma curva. Se o contato funciona, depois da fila essa chance deve **pular a partir do dia 14** e ficar igual nos dias 10 a 13. A comparação entre as duas curvas estima o efeito.

Limites: só há poucas semanas de fila e 2 a 3 alunos por semana com o amarelo de 14 dias, então o resultado vai ter intervalo largo. Mudanças de turma ou de calendário entre os períodos se confundem com o efeito. Serve para orientar, não para decidir.

---

## Sources

- Simulação de 08/12/2026: `variaveis.py` e `modelo_v1.json` sobre a extração do lake, de 06/04 a 26/10/2026 (alunos com até 330 dias de Clinic, não suspensos).
- `public.tickets` em 08/12/2026: tickets por motivo de 03/11 a 07/12.
- `public.sinais_diarios` em 08/12/2026: 61 alunos (NCL67, NCL68 e NCL69).
- [`docs/regras-v1.md`](../../../docs/regras-v1.md): cores, prazos, travas e recesso.
- [`src/modelo-risco/README.md`](../../../src/modelo-risco/README.md): o modelo em paralelo.

---

## Success Criteria

- [ ] Ficou decidido se as turmas antigas entram, e o número de pausas e a data da análise foram fixados antes do início.
- [ ] O teste terminou com o número de alunos combinado, sem parada por segurança, e o efeito foi publicado com intervalo de confiança, mesmo que seja zero.
- [ ] A decisão sobre a fase 2 (contato antecipado pelo modelo) foi tomada a partir desse número.
