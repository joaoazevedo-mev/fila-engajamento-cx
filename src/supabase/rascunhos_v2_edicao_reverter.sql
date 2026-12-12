-- Desfaz rascunhos_v2_edicao.sql e volta registrar_envio à versão da v1.
-- ATENÇÃO: apaga a coluna texto_sugerido (e com ela a marcação de editado).
-- texto_enviado, enviado_em e enviado_por ficam como estão.
-- O app precisa ter voltado a chamar registrar_envio só com 2 parâmetros.

drop function if exists public.registrar_envio(bigint, text, text);

alter table public.rascunhos
  drop constraint if exists rascunhos_sugerido_so_com_envio,
  drop column if exists editado,
  drop column if exists texto_sugerido;

create function public.registrar_envio(p_rascunho_id bigint, p_texto text)
returns public.rascunhos
language plpgsql
security definer
set search_path = ''
as $$
declare
  quem text := public.email_atual();
  txt  text := nullif(trim(coalesce(p_texto, '')), '');
  r    public.rascunhos;
begin
  if public.papel_atual() is null then
    raise exception 'Acesso restrito à equipe de CX.' using errcode = '42501';
  end if;
  if txt is null then
    raise exception 'A mensagem está vazia.';
  end if;
  if length(txt) > 2000 then
    raise exception 'A mensagem passou de 2.000 caracteres.';
  end if;

  update public.rascunhos x
     set texto_enviado = txt,
         enviado_em    = now(),
         enviado_por   = quem
   where x.id = p_rascunho_id
     and x.status = 'pronto'
     and exists (select 1 from public.tickets t
                  where t.id = x.ticket_id and t.status in ('aberto', 'contatado'))
  returning * into r;

  if not found then
    raise exception 'Rascunho não encontrado, ainda não está pronto ou o ticket já foi fechado.';
  end if;
  return r;
end $$;

revoke all on function public.registrar_envio(bigint, text) from public, anon;
grant execute on function public.registrar_envio(bigint, text) to authenticated, service_role;

notify pgrst, 'reload schema';
