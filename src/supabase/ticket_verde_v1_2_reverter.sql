-- Desfaz ticket_verde_v1_2.sql: build_fila_diaria volta à versão de ticket_verde_v1_1 (salva no backup).
do $r$
declare v text;
begin
  select def into v from cx_v1.backup_ticket_verde_v1_2 where funcao = 'cx_v1.build_fila_diaria(date)';
  if v is null then raise exception 'backup_ticket_verde_v1_2 vazio; nada foi desfeito'; end if;
  execute v;
end $r$;
drop table if exists cx_v1.backup_ticket_verde_v1_2;
