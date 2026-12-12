# Rascunho com IA: regras no código, prompt de voz e guardrails (Design)

**Spec**: `.specs/features/rascunho-ia/spec.md` (este design substitui a parte "modelo e prompt")
**Status**: Draft, 03/12/2026. Aguarda o OK do João nas decisões marcadas `n`.

---

## Por que mudar

O prompt v3.2 tem 33 regras, e quase metade delas são decisões que saem direto dos dados. Por exemplo: "se o onboarding não foi concluído e o Encontro de Abertura é em até 3 dias, cite a data". Hoje o modelo é quem aplica essas regras. Ele acerta quase sempre, e o erro só aparece rodando o eval. Cada regra nova pode quebrar as antigas, e o prompt fica preso a um modelo: o que funciona no `gpt-6-luna` precisa ser testado de novo em outro.

O curso de FDE diz a mesma coisa (aula de 12/11): "Lógica de negócio no código, nunca no prompt [...] regras determinísticas, não probabilísticas".

Inventário das 33 regras da v3.2, por camada:

| Camada | Quantas | Exemplos |
|---|---|---|
| Decisão (o código decide antes do modelo) | ~14 | pedido principal, complemento, qual data citar, prazo, se leva link, se personaliza |
| Entrada (o modelo só vê o que pode usar) | (junto com decisão) | a próxima mentoria só entra quando pode ser citada; no onboarding, o perfil não entra |
| Guardrail determinístico (o código confere o texto) | ~20 (9 já existem no `checar_rascunho`) | tamanho, link, termos proibidos, datas citadas ⊆ datas do plano |
| Guardrail de julgamento (juiz) | 4 | um pedido só, ligação direta com o formulário, não culpa o aluno |
| Voz e estilo (prompt) | ~8 | tom, "Oi, [Nome]", gênero, um parágrafo |

## Arquitetura

```mermaid
flowchart LR
    F[Fatos do aluno<br/>tabelas do Supabase] --> PL[1. Planejador<br/>código + regras]
    RG[regras.js<br/>config declarativa] --> PL
    PL --> P[Plano da mensagem<br/>JSON]
    P --> W[2. Escritor<br/>LLM de qualquer fornecedor<br/>prompt de voz curto]
    W --> G[3. Guardrails<br/>código, conferem contra o plano]
    G -- reprovou --> W
    G -- passou --> J[4. Juiz<br/>LLM, só anota]
    J --> R[(rascunhos)]
    R --> L[5. Líder revisa e envia<br/>N1: a IA sugere]
```

### 1. Planejador (código, determinístico)

- **Entrada:** os fatos estruturados do aluno, lidos das tabelas que o n8n já acessa: `tickets`, `sinais_diarios`, `presencas_mentoria`, `lw_progresso_aula`, `alunos_perfil` e `turmas_notion`. Não usa mais o texto pronto da `v_rascunho_entrada`.
- **Regras** em `regras.js`, uma configuração declarativa:
  - motivo → tipo de pedido e prioridade;
  - janela de "em breve" (3 dias);
  - textos de prazo;
  - quando citar a próxima mentoria;
  - quando personalizar e com quais campos do perfil, por tema de módulo.
- **Mudança na regra de negócio** = editar `regras.js` e o teste dele. O prompt não muda.
- **Saída:** o plano.

```json
{
  "turma": "NCL69",
  "pedido": { "tipo": "onboarding", "data": null },
  "complemento": { "tipo": "gravacao", "alvo": "o Encontro de Abertura" },
  "citar": { "mentorias": ["o Encontro de Abertura"], "datas": [] },
  "link": true,
  "prazo": "ainda esta semana",
  "perfil": null
}
```

- **Teste:** unitário. Cada caso do golden set tem o plano esperado, e a meta é 100%, sem variação. Uma regra nova quebra o teste, não a mensagem.

### 2. Escritor (LLM)

- **Prompt de voz**, umas 15 linhas, que só muda quando muda a voz da líder:
  - quem fala e para quem;
  - tom;
  - abertura "Oi, [Nome], sou a [Líder], líder da turma …";
  - gênero;
  - um parágrafo;
  - fechar com pergunta e o prazo do plano;
  - "escreva só o que o plano pede".
- O conteúdo do prompt de voz vem do documento de persona feito com a Carol (aula de 26/11: "Não é um system prompt lá de mil linhas").
- **Entrada:** só o plano. O modelo não consegue citar o que não recebeu.
- **Agnóstico de fornecedor:**
  - um adaptador traduz `{sistema, plano}` → corpo da API e resposta → `{texto, custo, latência}` para OpenAI e Anthropic;
  - trocar de modelo = trocar `CONFIG.PROVEDOR/MODELO` e rodar o eval nos dois.

### 3. Guardrails de saída (código)

- **Fonte única:** `guardrails.js`. Roda no n8n e no eval; o eval chama o mesmo arquivo via `osascript -l JavaScript` (não há Node na máquina; é o mesmo arquivo que roda no n8n), o que acaba com a duplicação SQL × Python.
- Recebe `(texto, plano)` e devolve `[{regra, gravidade, detalhe}]`.
- **As 12 de hoje**, com a regra 12 lendo o plano em vez da frase "sem presença registrada".
- **Novas, que só existem porque há plano:**
  - datas no texto ⊆ `plano.citar.datas`, cada uma no máximo 1 vez;
  - mentorias citadas ⊆ `plano.citar.mentorias`;
  - link presente se e somente se `plano.link`;
  - "líder da turma {turma}";
  - termina com pergunta;
  - no máximo 1 emoji;
  - nada de "a mentoria Abertura", percentual ou "X aulas/dias";
  - lista curta de palavras com gênero.
- **Gravidade:**
  - `bloqueia` → tenta de novo;
  - `ressalva` → vai para a líder com aviso.

### 4. Correção com feedback

- Reprovou: o pedido volta a `pendente` com o texto e a lista do que falhou gravados em `texto` e `checagens`.
- Na rodada seguinte (5 minutos depois), o escritor recebe o texto anterior e o que corrigir.
- Máximo de 3 tentativas (`REGRAS.TENTATIVAS`). Depois disso, `reprovado` com a lista.
- Por que na rodada seguinte e não na mesma: o nó do modelo no n8n é um só por item; fazer laço dentro da rodada exigiria repetir o nó ou um sub-workflow. Na rodada seguinte não muda nada no banco (`pegar_pedidos_rascunho` já devolve `texto` e `checagens`). O custo é até 10 minutos a mais nos casos que falham.
- Antes (v3.2), a nova tentativa repetia o mesmo pedido, sem dizer o que deu errado.

### 5. Juiz (LLM, aula de 17/11)

- **Só para o que regra em código não pega:**
  - um pedido principal só;
  - a ligação com o formulário é direta;
  - não cobra nem culpa;
  - o texto bate com o plano.
- **Saída:** veredito `aprovado` / `com ressalva` / `reprovado` + uma frase de justificativa. Não dá nota de 1 a 5.
- **Começa só anotando:** o veredito fica registrado e não bloqueia. Passa a bloquear quando concordar com a Carol em pelo menos 90% dos casos do golden set. Sem calibração, "você basicamente está automatizando uma opinião".
- Modelo do juiz diferente do escritor e com versão registrada.

### 6. Humano no loop

- Nível N1: a IA sugere, a líder revisa e envia.
- A diferença entre `texto` e `texto_enviado` é o sinal de qualidade em produção. Revisão semanal das mensagens mais editadas.

## Trace (o que fica gravado por rascunho)

Usa as colunas que já existem, sem mexer no schema:

| Coluna | Conteúdo novo |
|---|---|
| `entrada` | o plano em texto, exatamente como o escritor o recebe (ver decisão sobre `entrada` abaixo) |
| `prompt_versao` | versão do prompt de voz + versão das regras; em produção desde 03/12: `voz_v4+regras_v1` |
| `modelo` | `openai/gpt-6-luna` |
| `checagens` | problemas que bloqueiam e, prefixadas com `ressalva:`, as ressalvas. O veredito do juiz só existe no eval por enquanto |
| `tentativas`, `custo_usd`, `latencia_ms` | somados das tentativas |

## Golden set

- Os 24 casos de `casos_v3.json` ganham dois campos:
  - os fatos estruturados, no lugar do texto;
  - o plano esperado.
- Também ganham os campos da aula de 17/11: categoria, critério, gravidade e origem.
- Rodam três níveis:
  1. planejador: unitário, 100%;
  2. escritor + guardrails em 2 fornecedores;
  3. juiz contra o gabarito da Carol.

## Arquivos

- `src/n8n/rascunho/regras.js`: configuração.
- `src/n8n/rascunho/planejador.js`: fatos → plano.
- `src/n8n/rascunho/guardrails.js`: (texto, plano) → problemas.
- `src/n8n/rascunho/provedores.js`: adaptadores OpenAI e Anthropic.
- `src/n8n/rascunho/rascunho.js`: orquestra; o build gera os nós Code.
- `evals/prompt_voz_v*.md`: prompt do escritor (versões comparadas no eval).
- `evals/prompt_juiz_v1.md`: prompt do juiz.
- `evals/gerar_v4.py`: lê os casos estruturados e usa `planejador.js` e `guardrails.js` via `osascript -l JavaScript` (não há Node na máquina; é o mesmo arquivo que roda no n8n).

## Resultados (03/12)

Eval com os 22 casos (`evals/casos_v4.json`), `gpt-6-luna` esforço high, juiz `gpt-6.2-sol` com `evals/prompt_juiz_v1.md`, ainda não calibrado com a Carol. Uma rodada por versão; diferenças de 2 ou 3 casos estão dentro do ruído.

| Versão | Aprovado | Com ressalva | Reprovado | "Cobra o aluno" | "Soa como gente" (falhas) | 2+ perguntas |
|---|---|---|---|---|---|---|
| v3.2 (produção, prompt único) | 3 | 4 | 15 | 10 | 12 | 1 |
| voz v3 | 9 | 11 | 2 | 0 | 8 | 3 |
| voz v4 + pergunta final no plano | 7 | 15 | 0 | 0 | 10 | 0 |
| voz v4, 26 casos (com N1–N4 e correção do Abertura) | 14 | 10 | 2 | 0 | 9 | — |

- Escolhida: **voz v4**. A v3.2 foi julgada contra a entrada antiga, não contra um plano; "fiel ao plano" e "um pedido" pesam contra ela. "Cobra o aluno" e "soa como gente" não dependem disso.
- Os guardrails em código pegaram e corrigiram, com feedback, 7 de 26 textos na 1ª tentativa; nenhum ficou reprovado. As 2 reprovações do juiz (A1, D6) são de redação: "retomar a gravação" e espaço para "já assistiu" só para uma das duas gravações.
- Planejador rodado nos 17 tickets abertos de 03/12 (só leitura, sem chamar o modelo): achou que falta no Encontro de Abertura com onboarding concluído não virava pedido da gravação. Corrigido; os casos viraram N1 a N4 no eval.
- Dry-run no n8n (caso D3): um texto `pronto` sem ressalvas e, numa segunda rodada, um texto sem link bloqueado pelo guardrail e devolvido a `pendente` com o motivo.
- Testado e descartado (03/12): mudar só a regra da pergunta final no prompt de voz para ela não repetir o pedido. Nos 26 casos, a v4 repete o pedido na pergunta em 19 e fica vaga ("isso", "essa parte") em 2. Proibir a repetição baixou para 6, mas 12 ficaram vagas. Pedir para nomear o pedido sem repetir trouxe a repetição de volta em 25. O juiz conta as duas coisas como falha de "soa como gente", então a escolha entre repetir e ficar vago depende da calibração com a Carol. A outra saída é o plano pôr o pedido uma vez só, dentro da pergunta final, o que mexe no planejador e no prompt.

## Decisões em aberto

| Decisão | Proposta | Confirmado? |
|---|---|---|
| Fatos lidos direto das tabelas no n8n, sem view nova do Felipe | Sim: o n8n já lê com service_role; não mexe no schema | y (João, 03/12) |
| Plano gravado em `entrada`, sem coluna nova | Sim por agora. Na implementação, `entrada` guarda o texto que o escritor recebe (o plano renderizado), que é o que a líder e o eval precisam ler; coluna `plano jsonb` fica para o Felipe depois | y (João, 03/12) |
| `checar_rascunho` do banco | Deixa de ser chamado; a função fica no banco sem uso até o Felipe decidir | y (João, 03/12) |
| Juiz bloqueia? | Não. Só anota até ser calibrado com a Carol | y (João, 03/12) |
| Correção | Aprovado "na mesma rodada"; implementado na rodada seguinte, com feedback, até 3 tentativas (ver seção 4) | n (mudança depois da aprovação) |
| Motivo preventivo (mentoria em até 3 dias com módulo pendente) | O planejador sabe tratar; a carga ainda não abre esse ticket (Felipe) | y (João, 03/12) |
| v3.2 fica em produção até a nova versão passar no eval e no dry-run | Sim | y |

## Riscos

- **Prazo:** 5/12. O planejador e os guardrails são o núcleo e dá para testar no dia. O juiz e a calibração com a Carol podem passar da data sem bloquear o resto.
- **Mensagem mais "dura":** com menos liberdade, o texto pode sair mais repetitivo. O eval compara com a v3.2 antes de trocar.
- **Fatos estruturados:** as regras de leitura hoje estão na view do Felipe (por exemplo, "faltou" × "sem presença registrada"). O planejador precisa reproduzi-las, e o teste compara os dois nos casos reais de 03/12.
