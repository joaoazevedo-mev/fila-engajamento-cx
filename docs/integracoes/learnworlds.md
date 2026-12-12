# Dados da LearnWorlds para a fila de engajamento

Para: Felipe (dados). De: João (FDE). Testado em 24/11/2026 com 1 aluno da NCL67, curso `trilha-fundamental-ncl67`.

**Resumo.** Três chamadas cobrem quase todos os motivos de ticket: estrutura do curso, progresso do aluno e cadastro do aluno. O que a API **não** dá: data de cada aula assistida (então "dias sem atividade" precisa de snapshot diário), data das mentorias e entregas, e presença real nas lives.

---

## 1. Endpoints

Base `https://aulas.mevbrasil.com.br/admin/api/v2`. Headers: `Authorization: Bearer <token>`, `Lw-Client: <client id>`, `Accept: application/json`.

| Endpoint | Para quê | Frequência | Chamadas | Testado |
|---|---|---|---|---|
| `GET /courses/{course_id}/contents` | Estrutura: seções (módulos) e aulas, em ordem | 1×/dia por turma ativa | 1 por curso | sim |
| `GET /users/{user_id}/progress` | Progresso em **todos** os cursos do aluno, com detalhe por aula. Paginado (`meta.totalPages`, 20 por página) | 1×/dia por aluno ativo | 1 por aluno | sim |
| `GET /users/{user_id}/courses/{course_id}/progress` | Mesmo conteúdo, só de um curso | alternativa à de cima | 1 por aluno×curso | sim |
| `GET /users/{user_id}` | `last_login`, `tags`, `is_suspended`, `created` | 1×/dia por aluno ativo | 1 por aluno | sim |
| `GET /courses/{course_id}/users` | Listar matriculados da turma (evita depender de outra base para saber quem buscar) | 1×/dia por turma | paginado | **não** |

Não sei o limite de requisições (rate limit) da conta. Para ~N alunos são ~2N chamadas/dia; vale confirmar no admin antes de rodar a turma inteira.

**Atenção técnica:** o servidor só aceita **TLS 1.3**. Python com LibreSSL antigo (o do macOS) falha com `TLSV1_ALERT_PROTOCOL_VERSION`. Em ambiente com OpenSSL ≥ 1.1.1 não deve haver problema.

---

## 1b. Duas organizações de curso: até a NCL68 e da NCL69 em diante

| | NCL67 e NCL68 | NCL69 em diante |
|---|---|---|
| Aulas teóricas | 1 curso por turma (`trilha-fundamental-ncl67`, `…-ncl68`) | **1 curso único para todas as turmas**: `trilha-fundamental-mevclinic4` ("Trilha Fundamental - Aulas Teóricas - MEVClinic 4.0") |
| Mentorias | dentro do próprio módulo (última unidade) | **curso separado por turma**: `mentorias-trilha-fundamental-mevclinic-40-turma-69` (modelo: `trilha-fundamental-mentorias-turma-x`) |
| Ligação mentoria → módulo | a seção onde a mentoria está | **"Passo N" do curso de mentorias = "Módulo N" do curso teórico**; Passo 0 (Encontro de Abertura) = "Introdução à Trilha Fundamental" |

Validação (24/11): comparei o Passo N da 69 com a mentoria que está dentro do Módulo N na 67/68. A regra por número acertou 10 de 10, e uma regra por nome (radical das palavras) também acertou 10 de 10. **Usar o número; o nome serve como conferência.** Exemplo de por que o nome sozinho é arriscado: "Mentoria MEVClinic - Produto - Estruturação do Plano de Acompanhamento - Turma 6" (67/68) virou "Mentoria Produto Plano de Acompanhamento" (69).

Consequências:
- Na 69+, **o curso teórico não diz a turma do aluno**, porque é o mesmo para todas. A turma vem do curso de mentorias em que o aluno está matriculado (ou do Notion).
- `/users/{id}/progress` já traz os dois cursos numa chamada. A estrutura do curso teórico é buscada uma vez, não uma por turma.
- A troca da live pela gravação (abaixo) acontece **no curso de mentorias**, no Passo N.
- Um aluno transferido da 69 para a 70 mantém o progresso teórico, porque o curso é o mesmo. Só muda o curso de mentorias.
- O padrão de nome dos cursos de mentoria mudou ao longo do tempo (`mentorias-carpa-turma-66`, `mentorias-trilha-fundamental-mevclinic-40-turma-69`). Achar o curso da turma pela lista de cursos e pelo número da turma, conferindo à mão quando abrir uma turma nova.

**Que mentoria conta para presença e falta.** Só as mentorias ao vivo da **Trilha Fundamental da turma do aluno**:
- NCL67: lives dentro de `trilha-fundamental-ncl67`. NCL68: lives dentro de `trilha-fundamental-ncl68`.
- NCL69: lives do curso `mentorias-trilha-fundamental-mevclinic-40-turma-69`. NCL70 em diante: o curso de mentorias da turma, criado a partir de `trilha-fundamental-mentorias-turma-x` (ainda não existe na lista de 24/11).
- Não contam as outras trilhas do MEVClinic 4.0, que o aluno faz por escolha (por exemplo `trilha-vida-carreira-e-negocios`, `planos-de-acompanhamento`, `pilares-mev`), nem mentorias de outros produtos. Usar uma lista do que conta, não uma lista do que não conta: curso novo fora da lista fica de fora por padrão.

---

## 2. Tabelas propostas (gold)

### `lw_curso_aula` (estrutura, sobrescreve diário)
| Campo | Origem | Obs. |
|---|---|---|
| `course_id` | `contents.id` | ex.: `trilha-fundamental-ncl67` (1 curso fundamental por turma) |
| `section_id`, `section_title`, `section_ordem` | `sections[i].id/title`, índice | ordem = posição no array |
| `section_access` | `sections[i].access` | `soon` = seção ainda vazia; essas não aparecem no progresso |
| `unit_id`, `unit_title`, `unit_type`, `unit_ordem` | `learningUnits[j].*` | **cuidado:** aqui vídeo vem como `ivideo`, no progresso como `video` |
| `papel_unidade` | derivado (ver abaixo) | `teoria`, `mentoria_ao_vivo`, `gravacao_mentoria`, `entrega`, `feedback` |

Regra para `papel_unidade` (por convenção de nome, conferir em outras turmas):
- `googleMeet` → `mentoria_ao_vivo`
- vídeo com título começando em "Gravação Mentoria" → `gravacao_mentoria`
- `assessmentV2` → `entrega`
- `newSurvey` → `feedback`
- resto (`video`, `pdf`, `pbEbook`) → `teoria`

**Vínculo módulo → mentoria:** a mentoria pertence à seção onde está a unidade `mentoria_ao_vivo` ou `gravacao_mentoria`. Não precisa de tabela manual se o padrão se repetir nas outras turmas.

**A live vira gravação no mesmo lugar.** A mentoria é a última unidade do módulo. Antes de acontecer, é a unidade `googleMeet` (a live). Depois, a equipe coloca no mesmo lugar o vídeo "Gravação Mentoria – X". Na NCL67, em 24/11:

| Módulo | Última unidade | Estado |
|---|---|---|
| 1, 3 | só a gravação | live já aconteceu e foi trocada |
| 2 | live **e** gravação, em sequência | no meio da troca |
| 4 a 10 | só a live | ainda não aconteceu |

Consequências para o modelo:
- **Chave estável = (`section_id`, mentoria)**, não `unit_id`. A gravação é uma unidade nova, com outro `unit_id`, então o histórico por `unit_id` se perde na troca. Sugiro uma coluna `estado_mentoria` por seção: `live` (só googleMeet), `transicao` (as duas), `gravada` (só gravação).
- **Data em que a gravação ficou disponível** = primeiro `data_snapshot` em que a unidade `gravacao_mentoria` aparece na seção. É a única forma de saber há quantos dias o aluno "deve" a gravação, porque a API não traz data de publicação.
- No período `transicao`, a mentoria conta **uma vez**, não duas.

### `lw_progresso_aula_diario` (snapshot, 1 linha por aluno×aula×dia)

> Proposta de modelo. O que existe em 02/12/2026 é `public.lw_progresso_aula`, só com a foto do dia (uma linha por aluno × curso × aula), gravada pelo fluxo [`src/n8n/progresso-lw/`](../../src/n8n/progresso-lw/). Não guarda histórico.
| Campo | Origem (`progress_per_section_unit[].units[]`) | Obs. |
|---|---|---|
| `data_snapshot` | data da coleta | **é o que permite calcular inatividade** |
| `user_id`, `course_id`, `section_id` | | |
| `unit_id`, `unit_type` | | |
| `unit_status` | `completed` / `not_completed` | **não usar sozinho** (ver §4) |
| `unit_progress_rate` | 0–100, **pode ser decimal** | ex.: 2.67 |
| `time_on_unit` | segundos | |
| `unit_duration` | segundos; `null` em entrega, mentoria e formulário | |

Por curso, guardar também `status`, `progress_rate`, `completed_units`, `total_units`, `time_on_course`, `completed_at`.

### `lw_aluno_diario` (snapshot, 1 linha por aluno×dia)
| Campo | Origem (`/users/{id}`) | Obs. |
|---|---|---|
| `user_id` | `id` | |
| `last_login` | unix em segundos (decimal) | ver §4: login ≠ atividade |
| `tags` | lista | `mevclinic`, `mevclinic-matriculado`, `ob-partida`, `ob-perfil`, `ob-agendou`, `ob-fim`, `matricula-AAAA-MM`… lidas na hora, não da cópia do Form Perfil |
| `is_suspended` | bool | |
| `created` | unix | data de criação da conta |

**Não levar para o gold:** `email`, `first_name`, `last_name`, `username`, `fields`, `billing_info`, `utms`. A fila só precisa do primeiro nome, que pode vir da base de alunos.

---

## 3. Motivo de ticket → de onde vem

| Motivo (cor) | Fonte | Campo / cálculo | Coberto pela API? |
|---|---|---|---|
| 14 / 30 dias sem atividade (amarelo / vermelho) | snapshot do progresso | última `data_snapshot` em que `time_on_course` ou `completed_units` mudou | **sim, com snapshot** (não existe data por aula) |
| Mentoria em 3 dias com conteúdo pendente (verde) | progresso + estrutura + **agenda** | aulas `teoria` da seção da mentoria com rate < 90 (**sem contar** live nem gravação) | conteúdo sim; **data da mentoria não** |
| Entrega em 3 dias com conteúdo pendente (verde) | idem | aulas `teoria` das seções antes da entrega | conteúdo sim; **prazo não** |
| Entrega não feita (amarelo) | progresso | unidade `entrega` sem envio após o prazo | parcial: ver §4 sobre o significado do status |
| Faltou à mentoria (amarelo) | lista de presença do Meet | — | **não** (a unidade `googleMeet` não é presença) |
| Deve a gravação (usado na mensagem) | progresso + **presença do Meet** | seção com `estado_mentoria` = `gravada`/`transicao` **e** aluno **faltou à live** **e** unidade `gravacao_mentoria` com rate < 90 | parcial: a gravação vem da API, a falta vem do Meet |
| Falta no onboarding / onboarding não concluído em 7 dias (vermelho) | `tags` | ausência de `ob-fim` X dias depois de `ob-partida` | parcial: tag não tem data; precisa do snapshot para saber quando apareceu |
| Risco de entrada / 2+ amarelos | Notion / regra | — | fora da LearnWorlds |
| Etiqueta `mevclinic` ausente | `tags` | ausência = erro de dado, não "sem acesso" | sim |

---

## 4. Armadilhas encontradas no teste

1. **`unit_status` e `unit_progress_rate` discordam.** Achamos uma aula `not_completed` com rate 100. Regra sugerida: **assistida = `completed` ou rate ≥ 90**. Isso também cobre o caso do celular que não marca conclusão (decisão 9 da v2), mas não por completo: se o app não registra nada, o rate também fica baixo.
2. **Entrega com rate 100 e `not_completed`.** Hipótese: enviada e esperando correção. **A confirmar com a Carol** antes de usar em "Entrega não feita". Se a hipótese estiver certa, "enviou" = rate 100 ou `time_on_unit` > 0, não `completed`.
3. **`googleMeet` concluída não é presença.** Uma mentoria aparece `completed` com 1.477 s. Provavelmente o aluno clicou para entrar pela plataforma. Na NCL67, quem foi à mentoria Como avaliar pela lista do Meet costuma ter a unidade concluída, mas há aluno presente no Meet com a unidade não concluída (entrou pelo link direto). E depois que a live vira gravação, esse registro some. Presença continua vindo do Meet, e só das lives da trilha da turma.
4. **`last_login` não é atividade.** Sessão aberta no celular pode passar semanas sem novo login. Usar a variação diária de `time_on_course` como sinal principal e `last_login` só como apoio.
5. **Seções vazias somem do progresso** (`access = soon`). Fazer o join pela estrutura, não pelo progresso.
6. **`unit_type` muda entre endpoints** (`ivideo` × `video`). Juntar por `unit_id`.
7. **Gravação pendente não quer dizer que o aluno deve a gravação.** Quem foi à live não precisa assistir à gravação. No aluno testado, a "Mentoria Avaliar" está concluída e a "Gravação Mentoria – Avaliar" está com rate 0. Sem cruzar com a presença, todo aluno que foi à live recebe o motivo "deve a gravação".
8. **A gravação muda o progresso do módulo.** Quando a gravação entra, `total_units` aumenta e o `progress_rate` do curso cai, sem o aluno ter feito nada. Um aluno com o módulo 100% passa a ter "conteúdo pendente". Por isso a gravação fica fora do cálculo de teoria pendente e o rate do curso não serve como sinal.
9. **Gravação é longa** (1,5 a 2,3 h na NCL67). O corte de 90% vale, mas é onde o problema do celular que não registra mais pesa. A mensagem deve deixar espaço para "já vi".
10. **Classificação por título é frágil.** "Gravação Mentoria…" e o nome das seções são convenção da equipe, não um campo. Se mudar o nome no admin, a regra quebra em silêncio. Vale um alerta quando uma seção-módulo ficar sem unidade de mentoria.

---

## 5. Em aberto

- [ ] `GET /courses/{id}/users` existe e lista os matriculados? (não testado)
- [ ] Rate limit da conta.
- [ ] Significado de entrega com rate 100 + `not_completed` (Carol).
- [ ] O padrão módulo ↔ "Mentoria X" / "Gravação Mentoria – X" se repete em outras turmas (NCL66, NCL68)?
- [ ] A tag `matricula-AAAA-MM` resolve "espera longa conta da primeira matrícula"? Se for gravada só na primeira matrícula, sim.
- [ ] De onde vêm as datas de mentoria e de entrega (Notion? agenda do educacional?).
- [ ] Quem troca a live pela gravação, e em quanto tempo depois da mentoria? A unidade da live é sempre removida? (No módulo 2 da NCL67 as duas estão lado a lado; pode ser esquecimento ou regra.)
- [ ] Carol confere 1 aluno: o progresso da API bate com a tela da LearnWorlds?
