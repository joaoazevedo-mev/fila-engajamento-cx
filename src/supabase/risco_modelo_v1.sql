-- =====================================================================
-- Modelo de risco em modo paralelo (risco_modelo_v1)
--
-- O que é: todo dia uma rotina dá a cada aluno MevClinic (primeiros 330
-- dias, menos de 30 dias parado) a probabilidade de ficar os próximos 30
-- dias sem nenhum dia ativo (regressão logística, src/modelo-risco/).
--
-- O que NÃO faz: não abre, não muda e não fecha ticket. O app não lê essas
-- notas (RLS ligado, sem policy, sem grant para anon/authenticated). Só o
-- service role (rotina e análise) lê e grava.
--
-- Para comparar com a regra dos 14 dias: v_risco_modelo_paralelo marca,
-- por dia, quem a regra contataria (dias_parado >= 14) e quem o modelo
-- contataria com o mesmo número de contatos (as N maiores notas), separado
-- entre quem está na carga da fila (sinais_diarios) e quem não está.
--
-- Para desfazer: risco_modelo_v1_reverter.sql
-- =====================================================================

create table public.risco_modelo_diario (
  data_ref      date        not null,
  user_id       text        not null,
  modelo_versao text        not null,
  prob          numeric(7,6) not null check (prob >= 0 and prob <= 1),
  dias_parado   integer     not null check (dias_parado between 0 and 29),
  dados_ate     date,
  variaveis     jsonb,
  gravado_em    timestamptz not null default now(),
  primary key (data_ref, user_id, modelo_versao)
);

comment on table public.risco_modelo_diario is
  'Modo paralelo: nota diária do modelo de risco de pausa longa (30 dias sem atividade). Não alimenta tickets nem o app. Gravada pela rotina "risco-modelo-paralelo" (src/modelo-risco).';
comment on column public.risco_modelo_diario.prob is
  'Probabilidade de nenhum dia ativo de data_ref a data_ref + 29.';
comment on column public.risco_modelo_diario.dias_parado is
  'Dias desde o último dia ativo no lake (is_active_day), contados até data_ref. Mesma conta da regra dos 14 dias.';
comment on column public.risco_modelo_diario.dados_ate is
  'Último dia com dado de acesso no lake no momento da nota. Se for anterior a data_ref - 1, a nota do dia saiu com dado atrasado.';
comment on column public.risco_modelo_diario.variaveis is
  'Opcional. Variáveis usadas na nota (só contagens de atividade). A rotina diária não grava, para a carga ficar pequena: são recalculáveis do lake com src/modelo-risco/variaveis.py.';

alter table public.risco_modelo_diario enable row level security;
revoke all on public.risco_modelo_diario from anon, authenticated;


create view public.v_risco_modelo_paralelo
with (security_invoker = true) as
with base as (
  select r.data_ref, r.user_id, r.modelo_versao, r.prob, r.dias_parado, r.dados_ate,
         s.user_id is not null as na_fila,
         s.days_inactive       as dias_parado_fila,
         r.dias_parado >= 14   as regra_contataria
  from public.risco_modelo_diario r
  left join public.sinais_diarios s
    on s.snapshot_date = r.data_ref and s.user_id = r.user_id
),
ordenado as (
  select b.*,
         row_number() over w as posicao,
         count(*) filter (where b.regra_contataria) over (partition by b.data_ref, b.modelo_versao, b.na_fila) as contatos_regra
  from base b
  window w as (partition by b.data_ref, b.modelo_versao, b.na_fila order by b.prob desc, b.user_id)
)
select o.*,
       o.posicao <= o.contatos_regra as modelo_contataria
from ordenado o;

comment on view public.v_risco_modelo_paralelo is
  'Comparação diária regra × modelo com o mesmo número de contatos, separada por na_fila. Só service role.';

revoke all on public.v_risco_modelo_paralelo from anon, authenticated;
