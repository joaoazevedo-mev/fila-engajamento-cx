# 0001. A IA rascunha, a líder revisa e envia

- **Status:** Aceito
- **Data:** 2026-11-25
- **Quem decidiu:** João

## Contexto

A fila precisava de uma mensagem de primeiro contato personalizada para cada aluno. Havia caminhos mais ambiciosos: um agente que conversa com o aluno, envio pela API oficial do WhatsApp (templates da Meta) e um modelo próprio. Todos ampliavam o escopo antes de existir uma primeira versão em uso.

## Decisão

A IA gera um rascunho por ticket. A analista ou líder revisa no app, abre o WhatsApp dela com o texto preenchido e envia. Nada é enviado ao aluno sem uma pessoa.

## Consequências

- Não há integração com a Meta nem número oficial, e o risco de uma mensagem errada chegar ao aluno sem revisão é baixo.
- A qualidade passa a ser medida pela diferença entre o rascunho e o texto enviado (`rascunhos.texto` × `texto_enviado`). Isso só funciona se o envio sair pelo botão do app.
- O app não sabe se a mensagem foi de fato enviada: `enviado_em` registra que o WhatsApp foi aberto com o texto.

## Alternativas consideradas

- **Agente conversando com o aluno:** fica para depois, quando houver dados de uso dos rascunhos.
- **API oficial do WhatsApp:** exige templates aprovados e número da empresa. Fica para depois.
- **Modelo próprio ou ajustado:** sem volume nem dados que justifiquem por enquanto.
