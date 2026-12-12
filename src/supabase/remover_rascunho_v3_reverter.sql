-- Desfaz remover_rascunho_v3.sql: recria checar_rascunho (as duas versões) e v_rascunho_entrada,
-- com grants e comentários, a partir de cx_v1.backup_remover_rascunho_v3.
do $r$
declare v record; n int := 0;
begin
  for v in select ordem, objeto, def from cx_v1.backup_remover_rascunho_v3 order by ordem loop
    execute v.def;
    n := n + 1;
  end loop;
  if n <> 7 then raise exception 'backup_remover_rascunho_v3 com % de 7 linhas; nada foi desfeito', n; end if;
end $r$;
drop table if exists cx_v1.backup_remover_rascunho_v3;
