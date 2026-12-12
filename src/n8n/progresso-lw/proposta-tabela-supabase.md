# Progresso por aula da LearnWorlds: proposta de tabela no Supabase

Proposta para o Felipe aprovar ou ajustar. O fluxo do n8n já monta estas linhas; hoje grava numa tabela do próprio n8n (`lw_progresso_aula`). Quando a tabela abaixo existir, só troca o último passo.

## O que o fluxo faz

- Roda todo dia às 4h30, antes da carga e da geração dos rascunhos.
- Lê os grupos de turma da LearnWorlds (tag `mevclinic`, título "NCL 69") e acha o curso de cada turma:
  - **NCL67 e NCL68:** um curso por turma (`trilha-fundamental-ncl67`), teoria e gravação na mesma seção "Módulo N".
  - **NCL69 em diante:** curso só de mentorias (`mentorias-trilha-fundamental-mevclinic-40-turma-69`, seções "Passo N") e a teoria no curso compartilhado `trilha-fundamental-mevclinic4`, também em "Módulo N".
- Lista os matriculados do curso da turma (sem admin, instrutor ou suspenso) e puxa o progresso de cada um em cada curso.
- Grava **uma linha por aluno × aula** com a foto do dia e apaga a foto anterior. Não guarda histórico, porque a falta compensada não tem prazo.
- **Sem dado pessoal:** só o id do aluno na LearnWorlds (`lw_user_id`, o mesmo `user_id` dos tickets), sem nome nem e-mail.

Volume em 30/11/2026: 3 turmas, 112 pares aluno × curso, cerca de 9.300 linhas, 2 a 3 minutos por rodada.

## Tabela proposta

```sql
create table public.lw_progresso_aula (
  data_foto       date    not null,           -- dia da foto (fuso de São Paulo)
  user_id         text    not null,           -- id do aluno na LearnWorlds (= tickets.user_id)
  turma           text    not null,           -- NCL67, NCL69...
  curso_id        text    not null,
  papel           text    not null check (papel in ('trilha_turma', 'mentorias', 'teoria')),
  secao           text    not null,
  modulo_n        int,                        -- "Módulo N"/"Passo N" → N; "(Abertura)" → 0; entregas e aprofundamento → null
  unidade_id      text    not null,
  unidade_titulo  text    not null,
  unidade_tipo    text    not null,           -- video, googleMeet, pdf, pbEbook, assessmentV2, newSurvey
  eh_gravacao     boolean not null,           -- vídeo com título começando por "Gravação"
  status          text    not null,           -- completed / not_completed (critério da falta compensada, ver abaixo)
  percentual      numeric not null,           -- unit_progress_rate, 0 a 100, com casas decimais (ex.: 84.67)
  tempo_s         int     not null,
  duracao_s       int     not null,
  primary key (user_id, curso_id, unidade_id)
);
```

Gravação com `upsert` pela chave primária e, no fim, `delete where data_foto < hoje` (tira aula que saiu do curso ou aluno que saiu da turma). Escrita só pela service_role do n8n, como o resto.

## Como usar na falta compensada

```sql
-- assistiu à gravação da mentoria do módulo N da turma
select 1 from public.lw_progresso_aula
 where user_id = :user_id and turma = :turma and modulo_n = :modulo
   and eh_gravacao and status = 'completed';
```

Por que `status` e não `percentual`: o percentual é até onde o aluno chegou no vídeo, e pular para o fim já dá 100%. O `completed` só aparece quando o tempo assistido passa da regra de conclusão (80% da duração). Se quiser não depender da regra configurada em cada aula, a alternativa é `tempo_s >= 0.8 * duracao_s` (cuidado: rever um trecho também soma tempo).

## O que vimos nos dados reais (30/11)

- **Gravações achadas:** NCL67 módulos 0 a 3 e NCL68 módulos 0 a 2, todas pelo título.
- **Usar `status`, não `percentual`:** das 35 linhas de gravação com percentual de 80% ou mais, só 19 estão `completed`, e essas 19 têm tempo assistido de 88% da duração ou mais. As outras 16 chegaram ao fim sem assistir o bastante: 12 assistiram menos de 30 minutos de vídeos de 1h a 2h (pularam), e 4 ficaram entre 52% e 78% da duração. (Na primeira análise eu tinha lido isso ao contrário.)
- **O status da aula do Google Meet não é presença:** há alunos com `completed` em mentorias que ainda não aconteceram (NCL68 módulos 3, 4, 8 e 9). A presença continua vindo de `presencas_mentoria`.
- **NCL69:** o curso de mentorias ainda não tem gravação (a abertura é hoje). Quando entrar a primeira, conferir se o título segue o padrão "Gravação...".
- **Matriculados a mais:** o curso da NCL67 tem 31 matriculados, contra 21 alunos em `presencas_mentoria`. O join com os tickets pelo `user_id` resolve; as linhas a mais não atrapalham.
