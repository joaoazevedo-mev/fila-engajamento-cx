# Prompts do Lovable: fase 2 (dados reais)

Base: guia do Supabase do Felipe (26/11) e conferência no banco no mesmo dia.
Mande um prompt por vez e teste antes de mandar o próximo.

---

## Prompt 6: ligar a fila ao banco real

```
Vamos trocar os dados fictícios pelo banco real. O Supabase já está pronto (projeto SEU_PROJETO).

REGRAS
- Não crie tabelas, views, funções, policies nem migrations. O schema é de outra pessoa.
- Use só o client que já existe (src/integrations/supabase/client.ts), com a chave publishable. Nunca use service_role.
- Nunca faça insert, update ou delete em tickets, ticket_eventos ou silenciamentos. As mudanças passam só pelas funções RPC abaixo.
- Não registre dados de aluno (nome, telefone, perfil) no console nem os envie a serviços externos.
- Atualize src/integrations/supabase/types.ts com o schema atual do banco, se der, sem alterar nada no banco.
- Use @tanstack/react-query (já instalado) para leitura e para as mutações.

1. ACESSO
- O login com Google continua como está.
- Depois do login, chame supabase.rpc('papel_atual').
  - null: mostre uma tela "Acesso restrito" com o texto "O e-mail {email} não está liberado na equipe de CX. Fale com a Pamella ou com o João." e o botão Sair. Não carregue a fila.
  - 'analista' ou 'admin': mostre a fila. Guarde o papel num contexto (usePapel) que os próximos prompts vão usar.

2. REMOVER O MOCK
- Apague src/data/mock.ts, gerarTickets, gerarEventosIniciais, o aviso "Protótipo com dados fictícios" e o botão "Restaurar dados de exemplo".
- Os tipos que ainda servirem vão para src/lib/tipos.ts.
- Troque src/data/feriados.ts pela leitura da tabela feriados (colunas data, nome, tipo; tipo 'recesso' também não é dia útil). As funções de dia útil continuam no front, só que com essa lista.
- "Hoje" vem de supabase.rpc('hoje_sp'), não do relógio do navegador.

3. A FILA: view v_fila
- Leia select * from v_fila. Ela só traz tickets com status 'aberto' ou 'contatado'.
- Colunas usadas: ticket_id, user_id, turma, dona_email, dona_nome, em_cobertura, sem_dona, aluno_nome, primeiro_nome, telefone_e164, telefone_status, whatsapp_url, cor, cor_rank, motivos (array de códigos), motivos_texto, status, aberto_em, prazo_em, conferir_ate, contatado_em, contatado_por, canal_contato, observacao, aluno_voltou, situacao, dias_uteis_aberto, proxima_mentoria_data, proxima_mentoria_tema, onboarding_estado, perfil_respondido_em, perfil_razao_entrar, perfil_pratica_mev, perfil_barreiras, perfil_principal_barreira, perfil_apoio_desejado, perfil_objetivo_clinico_12m.
- NÃO mostre perfil_objetivo_negocio_12m em lugar nenhum. A decisão sobre esse campo está pendente.

Rótulos dos códigos de motivos (código desconhecido: mostre o próprio código):
  inativo_30d         -> "30+ dias sem estudar"
  inativo_14d         -> "14+ dias sem estudar"
  falta_mentoria      -> "Faltou à mentoria"
  falta_onboarding    -> "Faltou ao onboarding"
  onboarding_travado  -> "Onboarding não concluído"
  risco_entrada       -> "Esperou muito pela turma"
  pagamento_prorrogado-> "Pagamento prorrogado"

Filtro de líder
- Opções: as donas distintas da v_fila (dona_email, dona_nome) e "Todas".
- Ao abrir: se o e-mail logado é dona de algum ticket, começa na própria fila; senão, em "Todas".
- Qualquer analista pode trocar para outra líder ou para "Todas". Todo mundo vê tudo; quem cobre férias troca o filtro.
- em_cobertura = true: selo "cobertura" na linha. sem_dona = true: selo vermelho "sem dona". Esses tickets aparecem em "Todas".

Filtro de cor: Todas, Vermelho, Amarelo. Hoje não existe ticket verde. Tire o verde do filtro e dos cards, mas deixe o código aceitar 'verde' se um dia vier.
Filtro de status: "Aberto e contatado" (padrão), "Aberto", "Contatado". Fechados ficam para outro prompt.

Cards do topo, sempre respeitando o filtro de líder:
- Vermelhos: abertos vermelhos ("contato hoje")
- Amarelos: abertos amarelos ("até 2 dias úteis")
- Atrasados: situacao = 'atrasado' ("prazo vencido sem contato"), em vermelho quando > 0
- Conferir hoje: situacao = 'conferir_hoje' ("conferir resposta")

Ordem da lista: situacao (atrasado, vence_hoje, conferir_hoje, no_prazo, aguardando_conferencia), depois cor_rank decrescente, depois aberto_em crescente.
Coluna Prazo: igual à de hoje, usando prazo_em (status aberto) e conferir_ate (status contatado). Para "atrasado há N dias úteis", conte com os feriados do banco.
Coluna Motivos: um chip por código, com motivos_texto no tooltip.

4. PAINEL DO TICKET
- Cabeçalho: aluno_nome, selo da cor, status, "turma · dona_nome" e "(cobertura)" se em_cobertura.
- Caixa de prazo: igual à de hoje, com prazo_em. A regra da cor usa o código 'falta_mentoria' (amarelo com falta na mentoria = 1 dia útil).
- "Por que este aluno está na fila": motivos_texto e os chips. Se aluno_voltou = true, mostre um aviso verde: "O sinal sumiu: o aluno voltou a estudar."
- Contato: botão "Abrir WhatsApp" com href = whatsapp_url, mais o número formatado e Copiar. Se telefone_e164 for nulo ou telefone_status for diferente de 'ok', esconda o WhatsApp e mostre "Telefone a confirmar". Tire o campo e-mail.
- Próxima mentoria (se houver): data dd/mm e tema.
- Onboarding (se houver): onboarding_estado.
- Perfil (só se perfil_respondido_em existir): razão de entrar, prática MEV, barreiras, principal barreira, apoio desejado, objetivo clínico em 12 meses. perfil_barreiras vem como texto de array JSON: faça o parse e mostre como chips; se o parse falhar, mostre o texto.
- Histórico: select * from ticket_eventos where ticket_id = X order by em. Tipos: aberto, cor, motivos, sinal, contato, fechado. por_email 'sistema' aparece como "sistema". Mostre o detalhe quando houver.

5. AÇÕES (só por RPC)
- Registrar contato (status aberto), com o formulário atual:
  supabase.rpc('registrar_contato', { p_ticket_id, p_canal: 'whatsapp'|'telefone'|'outro', p_observacao }) e observação de até 140 caracteres.
- Fechar, com supabase.rpc('fechar_ticket', { p_ticket_id, p_motivo }):
  - Status contatado: mantenha a seção "Acompanhamento" com os dois botões ('respondeu' e 'mensagem_extra'). Embaixo, um link "Outro motivo" abre três opções:
      cancelou        -> "Aluno cancelou ou está saindo"
      fora_do_escopo  -> "Caso de outra área (financeiro, suporte…)"
      ticket_indevido -> "O sinal estava errado"
  - Status aberto: abaixo do formulário de contato, um botão discreto "Fechar sem contato" com só essas três opções.
  - Antes de fechar por uma dessas três, peça confirmação (AlertDialog): "O ticket será fechado e não reabre."
- Pausar novos tickets do aluno: botão discreto no fim do painel que abre um diálogo com:
  - data "até" (padrão hoje + 30 dias, máximo hoje + 60);
  - justificativa obrigatória;
  - aviso: "Não fecha este ticket e não dá para desfazer pelo app."
  Chama supabase.rpc('silenciar_aluno', { p_user_id: user_id, p_ate: 'AAAA-MM-DD', p_justificativa }).
- Em todas as ações: desabilite o botão enquanto envia. Em erro, mostre toast com error.message do jeito que veio (já vem em português). Em sucesso, invalide a v_fila e os eventos do ticket e mostre os toasts de hoje.

6. RODAPÉ
- "Fila atualizada em dd/mm às hh:mm", com processada_em da última linha de cargas com status = 'processada' (ordenar por snapshot_date desc).
- Se essa snapshot_date não for hoje e hoje for dia útil, mostre no topo um aviso amarelo: "A fila de hoje ainda não foi carregada."
- Texto das regras: "Vermelho: contato no mesmo dia útil · Amarelo: até 2 dias úteis (falta na mentoria: 1 dia útil). O prazo vale até o contato registrado."

7. TESTES
- Apague os testes que dependem do mock.
- Mantenha ou escreva testes para as funções puras: dias úteis com feriados e recesso, ordenação por situacao, rótulos de motivos, parse de barreiras (inclusive texto inválido).
- Rode os testes e confirme que passam.
```

---

## Prompt 7: telas de admin e silenciados

Mande depois de testar o Prompt 6.

```
Agora as telas de administração. Mesmas regras do prompt anterior: não crie nada no banco e use só a chave publishable.

1. NAVEGAÇÃO
- Cabeçalho com abas: "Fila", "Silenciados" (todos veem) e "Admin" (só quando usePapel() = 'admin').
- Se alguém que não é admin abrir a rota de admin, redirecione para a fila.

2. SILENCIADOS (leitura)
- Lista de silenciamentos com ate >= hoje (rpc hoje_sp).
- Mostre o nome do aluno (alunos_contato.nome, ligado por user_id), até quando, justificativa, quem criou e quando.
- Texto fixo: "Para encerrar uma pausa antes da data, fale com o responsável pelo banco."

3. ADMIN: quatro abas. A gravação é direta nas tabelas; o RLS já deixa só o admin escrever. Mostre os erros do banco como vierem.

a) Equipe (tabela equipe: email, nome, papel, ativo)
- Lista com nome, e-mail, papel e situação (ativo/inativo).
- Adicionar: e-mail (aceite só @mevbrasil.com e converta para minúsculas), nome e papel (analista ou admin).
- Editar nome e papel; desativar/reativar mudando ativo.
- NÃO existe excluir. Não ofereça esse botão.
- Se o banco recusar desativar ou rebaixar o último admin, mostre a mensagem dele.

b) Donas das turmas
- Mostre turmas_notion (turma_nome, lider_email), só leitura, como "Líder no Notion".
- Ao lado, a troca manual na tabela turmas (cohort, lider_email, ativa). Para trocar, escolha a líder entre as pessoas ativas da equipe.
- Explique na tela: "A fila usa, nesta ordem: cobertura vigente, troca manual e líder do Notion."

c) Coberturas (tabela coberturas: cohort, substituta_email, inicio, fim)
- Lista, adicionar, editar e excluir.
- Turma: escolha entre as turmas de turmas_notion. Substituta: escolha entre as pessoas ativas da equipe.
- Valide fim >= inicio. Marque como "vigente" quando hoje estiver no período.

d) Feriados (tabela feriados: data, nome, tipo 'feriado' ou 'recesso')
- Lista do ano atual e do próximo, adicionar, editar e excluir.
- Aviso: "Feriado e recesso não contam como dia útil: mudam prazos e aberturas."

4. TESTES: validação de e-mail da equipe e de datas da cobertura. Rode e confirme que passam.
```

---

## Depois (não mandar ainda)

- Indicadores (`v_kpi_prazo`, `v_kpi_retomada`): esperar a decisão sobre os tickets antigos, senão o % no prazo nasce distorcido.
- Histórico de tickets fechados por aluno.

---

## Prompt 8: ajustes do banco de 26/11 (dona no ticket, presença nas mentorias)

Base: respostas do Felipe de 26/11, conferidas no banco.

```
O banco mudou hoje. Ajuste o app. Mesmas regras de antes: não crie nada no banco, use só a chave publishable e não grave direto em tickets, ticket_eventos ou silenciamentos.

1. TIPOS
- Atualize src/integrations/supabase/types.ts com o schema atual, sem alterar o banco.
- As tabelas turmas e coberturas não existem mais. A coluna em_cobertura saiu da v_fila.
- A v_fila ganhou: mentorias_realizadas, mentorias_presente, ultima_mentoria_data, ultima_mentoria_tema, ultima_mentoria_presente, mentorias_resumo e onboarding_etiqueta.

2. REMOVER COBERTURA
- Apague em_cobertura de src/lib/tipos.ts, o SeloCobertura da lista (src/routes/index.tsx) e o " (cobertura)" do painel (src/components/fila/PainelTicket.tsx).
- Tire do AGENTS.md a nota sobre o selo de cobertura.

3. SEM DONA
- sem_dona = true agora significa que a líder da turma no Notion não está ativa na equipe de CX.
- Troque o selo "sem dona" por "líder inativa", com o tooltip "A líder desta turma no Notion não está ativa na equipe de CX. Avise a Pamella ou o João."
- Se dona_nome vier vazio, mostre dona_email.

4. MENTORIAS NO PAINEL
- Nova seção "Mentorias", logo acima de "Próxima mentoria".
- Se mentorias_realizadas > 0: mostre mentorias_resumo do jeito que vem (exemplo: "esteve em 2 de 4 mentorias; última: Como prescrever (17/11), faltou").
- Se mentorias_realizadas = 0 ou for nulo: "A turma ainda não teve mentorias."
- Não calcule nada no front e não leia a tabela presencas_mentoria; use só as colunas da v_fila.

5. HISTÓRICO: novos tipos de evento
Rótulos em src/lib/eventos.ts:
  prazo  -> "Prazo ajustado"
  ajuste -> "Ajuste de dados"
  dona   -> "Líder da turma alterada"
  turma  -> "Turma alterada"
- dona: o detalhe vem como "email_antigo → email_novo" (ou "→ sem dona"). Mostre os nomes da equipe quando houver; senão, o e-mail.
- prazo e ajuste: mostre o detalhe do jeito que vem.
- Tipo desconhecido continua mostrando o próprio código.

6. TESTES
- Rótulos e formatação dos novos eventos (inclusive dona com "sem dona").
- Seção Mentorias com mentorias_realizadas 0, nulo e > 0.
- Rode os testes e confirme que passam.
```

---

## Prompt 9: mensagem sugerida pela IA no painel do ticket

**Só mande depois que a migração `rascunhos_v1` estiver aplicada no banco.** Antes disso a tabela e as funções não existem e o Lovable não consegue gerar os tipos.

Base: [`src/supabase/rascunhos_v1.sql`](../../src/supabase/rascunhos_v1.sql) e o fluxo combinado em 26/11. O rascunho já vem pronto, e "Abrir WhatsApp" leva o texto preenchido. A analista revisa e aperta enviar no WhatsApp.

```
Vamos mostrar no painel do ticket a mensagem sugerida pela IA e levá-la preenchida para o WhatsApp. Mesmas regras de antes: não crie nada no banco, use só a chave publishable, nunca use service_role e não grave direto em nenhuma tabela. A tabela rascunhos só muda pelas funções pedir_rascunho e registrar_envio.

1. TIPOS
- Atualize src/integrations/supabase/types.ts com o schema atual, sem alterar o banco.
- Novos: tabela rascunhos e as funções pedir_rascunho(p_ticket_id uuid) e registrar_envio(p_rascunho_id bigint, p_texto text). As duas devolvem a linha de rascunhos.
- Não use criar_pedidos_rascunho, pegar_pedidos_rascunho nem v_rascunho_entrada. São do n8n e o app não tem permissão.

2. LEITURA
- Para o ticket aberto no painel: select id, versao, status, texto, gerado_em, pedido_por, texto_enviado, enviado_em, enviado_por from rascunhos where ticket_id = X and status <> 'descartado' order by versao desc limit 1.
- Não leia nem mostre entrada, checagens, erro, custo_usd, latencia_ms, modelo ou prompt_versao.
- Enquanto o status for 'pendente' ou 'gerando', refaça a consulta a cada 10 segundos. Pare quando mudar ou quando o painel fechar.

3. SEÇÃO "MENSAGEM SUGERIDA"
Nova seção no painel, logo acima de "Contato". Só aparece para ticket com status 'aberto', ou 'contatado' com texto_enviado preenchido.

Troca dos marcadores (função pura em src/lib/rascunho.ts):
- [Nome]  -> primeiro_nome do ticket (v_fila)
- [Líder] -> primeiro nome de quem está logado, pelo nome na tabela equipe. Se não achar, o primeiro nome de dona_nome.
- Troque todas as ocorrências. Não mexa no resto do texto.

Estados, conforme o rascunho mais recente:
- Nenhum rascunho, ou status 'reprovado' ou 'erro': "Sem mensagem sugerida para este ticket. Escreva direto no WhatsApp." e o botão "Gerar mensagem".
- 'pendente' ou 'gerando': "Gerando a mensagem. Pode levar alguns minutos." com um indicador discreto. Sem botões.
- 'pronto' e enviado_em vazio:
  - Uma caixa de texto editável com o texto já com os marcadores trocados.
  - Contador "N / 2000". Linha de apoio: "Sugestão da IA. Revise antes de enviar."
  - Link "Voltar ao texto sugerido", que só aparece depois de alguma edição.
  - Botão "Nova versão", que chama pedir_rascunho. Se houver edição não salva, peça confirmação antes: "Você vai perder as alterações. Gerar outra versão?"
- 'pronto' e enviado_em preenchido: "Aberta no WhatsApp em DD/MM às HH:MM por {nome da equipe ou e-mail}" e o texto_enviado só para leitura. Se o ticket ainda estiver 'aberto', mantenha o botão "Abrir WhatsApp de novo", que repete o passo 4 com o mesmo texto.
- Ticket 'contatado': só a linha "Aberta no WhatsApp..." e o texto, sem botões.

Mensagens de erro das funções: mostre error.message num toast, do jeito que vem. Elas já estão em português.

4. ABRIR O WHATSAPP COM O TEXTO
- Na seção Contato, quando houver rascunho 'pronto', o botão "Abrir WhatsApp" passa a usar:
  href = whatsapp_url + "?text=" + encodeURIComponent(texto da caixa)
  whatsapp_url vem no formato https://wa.me/5511999999999, sem parâmetros.
- O link abre em nova aba (target="_blank", rel="noopener"). Monte o href na hora do render, com o texto atual. Não abra a janela depois de um await, porque o navegador bloqueia o pop-up.
- No clique, chame supabase.rpc('registrar_envio', { p_rascunho_id, p_texto }) sem bloquear a abertura. Se der erro, mostre o toast. Depois do sucesso, refaça a consulta do passo 2.
- Antes de habilitar o botão, confira o texto:
  - vazio -> "A mensagem está vazia."
  - mais de 2000 caracteres -> "A mensagem passou de 2.000 caracteres."
  - sobrou "[", "]" ou "{{" -> "Troque o trecho entre colchetes antes de abrir."
  Com problema, desabilite o botão, mostre o motivo e ofereça o link secundário "Abrir sem mensagem", que usa só whatsapp_url.
- Sem rascunho pronto, o botão continua como hoje: só whatsapp_url.
- Telefone a confirmar (telefone_e164 nulo ou telefone_status diferente de 'ok'): continua sem WhatsApp. Na seção Mensagem sugerida, ponha um botão "Copiar mensagem" no lugar.
- Não registre o contato automaticamente. O formulário de registrar_contato continua igual. Abaixo do botão, mostre a dica "Depois de enviar, registre o contato abaixo."

5. NÃO FAZER
- Não mostre o texto da mensagem em log, console ou serviço externo.
- Não salve o texto editado em localStorage.
- Não chame a OpenAI nem nenhuma IA a partir do app.

6. AGENTS.md
- Acrescente: "rascunhos: só leitura no app; mudanças só por pedir_rascunho e registrar_envio. enviado_em quer dizer que a analista abriu o WhatsApp com o texto, não que a mensagem foi enviada."

7. TESTES (sem dados reais de aluno)
- Troca dos marcadores: um e vários [Nome] e [Líder], nome com acento, líder não encontrada na equipe.
- Montagem do link: acentos, quebra de linha, emoji, "&" e "?" no texto.
- Validação: vazio, 2000 e 2001 caracteres, colchete sobrando, "{{PLATAFORMA}}" sobrando.
- Estados da seção para cada status: nenhum, pendente, gerando, pronto, pronto já enviado, reprovado, erro, e ticket contatado.
- Rode os testes e confirme que passam.
```

**Antes de mandar, confira:**
- A migração foi aplicada e o Felipe revisou.
- O n8n confere pedidos a cada poucos minutos no horário de trabalho, e não só depois da carga das 5h41. Senão "Nova versão" fica esperando até o dia seguinte.

---

## Prompt 10: gravar o texto sugerido junto com o envio

**Só mande depois que a migração `rascunhos_v2_edicao` estiver aplicada no banco.** Até lá o app continua funcionando com a chamada de 2 parâmetros. Só não dá para medir edição.

Base: [`src/supabase/rascunhos_v2_edicao.sql`](../../src/supabase/rascunhos_v2_edicao.sql). O banco guarda o rascunho com `[Nome]` e `[Líder]`, e o app manda o texto com os nomes trocados. Comparar os dois marcaria toda mensagem como editada. Por isso o app passa a mandar também o texto que mostrou na caixa antes de qualquer edição.

```
Vamos gravar, junto com o envio, o texto sugerido que apareceu na caixa. Mesmas regras de antes: não crie nada no banco, use só a chave publishable, nunca use service_role e não grave direto em nenhuma tabela.

1. TIPOS
- Atualize src/integrations/supabase/types.ts com o schema atual, sem alterar o banco.
- Muda: registrar_envio agora é (p_rascunho_id bigint, p_texto text, p_texto_sugerido text default null). Continua devolvendo a linha de rascunhos.
- Novos em rascunhos: texto_sugerido (text) e editado (boolean, calculado pelo banco). O app não lê nem mostra essas duas colunas.

2. TEXTO SUGERIDO
- O texto sugerido é o texto do rascunho com [Nome] e [Líder] já trocados, exatamente o valor inicial da caixa. Use a mesma função de src/lib/rascunho.ts que preenche a caixa.
- Calcule a partir do rascunho carregado no passo 2 do prompt 9, não do estado da caixa. Edições na caixa não mudam o texto sugerido.
- "Voltar ao texto sugerido" continua voltando para esse mesmo texto.

3. CHAMADA
- No clique de "Abrir WhatsApp", troque a chamada por:
  supabase.rpc('registrar_envio', { p_rascunho_id, p_texto, p_texto_sugerido })
  p_texto continua sendo o texto atual da caixa.
- "Abrir WhatsApp de novo" (rascunho já enviado) continua mandando só { p_rascunho_id, p_texto }. O banco mantém o texto sugerido da primeira chamada.
- Todo o resto do prompt 9 continua igual: abrir a aba antes do await, toast com error.message, refazer a consulta depois do sucesso.

4. NÃO FAZER
- Não mostre "editado" nem o texto sugerido na tela. É um indicador interno.
- Não mostre o texto em log, console ou serviço externo.

5. TESTES (sem dados reais de aluno)
- O texto sugerido é igual ao valor inicial da caixa, com um e vários [Nome] e [Líder].
- Editar a caixa não muda o texto sugerido enviado.
- A chamada de "Abrir WhatsApp" manda os três parâmetros; a de "Abrir WhatsApp de novo", só dois.
- Rode os testes e confirme que passam.
```

**Antes de mandar, confira:**
- A migração `rascunhos_v2_edicao` foi aplicada e o Felipe revisou.

**Depois, confira no banco:** abra um ticket de teste, edite uma palavra e clique em "Abrir WhatsApp". A linha do rascunho deve ter `texto_sugerido` preenchido e `editado = true`. Repita sem editar: `editado = false`.

## Prompt 11: reativar aluno pausado e fechar por "já falei nesta semana"

Enviado em 08/12/2026, depois da migration `acoes_v2_reativar_contato_recente` (ver `src/supabase/acoes_v2_reativar_contato_recente.sql`). Commit no Lovable: aefe393.

```text
O banco mudou hoje. Ajuste o app. Mesmas regras de antes: não crie nada no banco, use só a chave publishable e não grave direto em tickets, ticket_eventos ou silenciamentos. Atualize src/integrations/supabase/types.ts com o que está abaixo.

O que mudou no banco:
- Nova RPC reativar_aluno(p_user_id text) → integer. Só admin. Encerra todas as pausas ativas do aluno e devolve quantas encerrou. Erros já vêm em português ("Só admin pode reativar os tickets de um aluno.", "Este aluno não tem pausa ativa.").
- silenciamentos ganhou ate_original (date), encerrado_em (timestamptz) e encerrado_por (text). Pausa encerrada fica com ate = ontem, então já some da lista de Silenciados (que filtra ate >= hoje). Não precisa mudar a consulta.
- Novo motivo de fechamento 'contato_recente'. fechar_ticket aceita esse motivo para ticket aberto. Fecha sem contato.

1. SILENCIADOS: BOTÃO "REATIVAR" (só admin)
- Na tela Silenciados, quando usePapel() = 'admin', mostre em cada linha um botão "Reativar tickets" (variant outline, size sm).
- Um aluno pode ter várias pausas ativas (linhas repetidas). O botão encerra todas do aluno de uma vez. Pode manter as linhas como estão; depois do sucesso todas somem.
- Ao clicar, peça confirmação (AlertDialog): título "Reativar tickets de {nome do aluno}?", texto "A pausa acaba hoje. Se o sinal continuar, um ticket pode abrir na próxima carga."
- Confirmado: supabase.rpc('reativar_aluno', { p_user_id }). Sucesso: toast "Tickets de {primeiro nome} reativados." e invalide as queries ["silenciamentos"] e ["v_fila"]. Erro: toast.error com a mensagem do banco.
- Analista não vê o botão.

2. NOVO MOTIVO "JÁ FALEI COM O ALUNO NESTA SEMANA"
- Em src/lib/eventos.ts e no tipo MotivoFechamento, inclua 'contato_recente' com o nome "Já falei com o aluno sobre isso nesta semana".
- Ele aparece só em "Fechar sem contato" (ticket aberto), como a primeira opção, acima das três atuais. Não aparece em "Outro motivo" do ticket contatado.
- A confirmação desse motivo tem outro texto: "O ticket será fechado sem contar um novo contato. Se o sinal continuar, um ticket pode abrir na semana que vem." Para os outros três motivos mantenha "O ticket será fechado e não reabre."
- No histórico, o evento de fechamento com detalhe 'contato_recente' mostra o mesmo nome.

Não mude mais nada. Atualize os testes que cobrem OUTROS_MOTIVOS e a tela Silenciados, se existirem, e a linha de RPCs no AGENTS.md (inclua reativar_aluno).
```
