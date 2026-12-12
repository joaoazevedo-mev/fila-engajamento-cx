# 0002. Acesso só da equipe e gravação só por RPC

- **Status:** Aceito
- **Data:** 2026-11-17
- **Quem decidiu:** João

## Contexto

O app é feito no Lovable e fala com o Supabase direto do navegador, com a chave pública. O app mostra telefone de aluno e registra quem fez cada contato. Com `update` direto nas tabelas, qualquer pessoa logada poderia, pela API, gravar outro autor ou mudar cor e prazo de um ticket. A ideia também era que ninguém precisasse abrir o Supabase no dia a dia.

## Decisão

- Só entra quem está ativo na tabela `equipe`, com papel `analista` ou `admin`. O login é pelo Google, com consentimento "Interno" (contas fora do Workspace são barradas pelo próprio Google).
- Todas as tabelas têm RLS e nenhum acesso para `anon`.
- O app não grava direto em `tickets`, `ticket_eventos`, `silenciamentos` nem `rascunhos`. Usa funções RPC `security definer` que tiram a autoria do JWT.
- Admins gerenciam a equipe e os feriados pela tela do app. Ninguém é apagado, só desativado, e o último admin não pode sair.
- `service_role` fica só no n8n e no pipeline, nunca no app.

## Consequências

- Toda ação nova do app precisa de uma função no banco, o que exige migration e revisão.
- A autoria e o histórico são confiáveis: ticket e evento mudam juntos ou nenhum muda.
- Objetos novos no schema `public` nascem com permissão total para `anon` e `authenticated` no Supabase. Toda migration precisa de `revoke` explícito.

Detalhes: [`.specs/features/controle-de-acesso/spec.md`](../../.specs/features/controle-de-acesso/spec.md).

## Alternativas consideradas

- **Qualquer e-mail @mevbrasil.com:** daria acesso a telefone de aluno para quem não é do CX.
- **Gravação direta com RLS por coluna:** não impede gravar outro autor nem garante que ticket e histórico mudem juntos.
