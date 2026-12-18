-- Esboço para a zzz413 (cliente desativado não gera atraso), carregado DEPOIS de esbocos-gestao.sql: o que falta para as
-- 10 funções que ela remenda compilarem (as de SQL) e para o teste chamar prazos_em_risco, meu_dia, gestao_prazos e
-- relatorio_mes, mais eventos_dominio (o gatilho).
alter table public.design_deliverables add column titulo text, add column updated_at timestamptz default now();
alter table public.demandas_edicao add column titulo text, add column updated_at timestamptz default now();
alter table public.conteudos add column titulo text, add column linha_id uuid, add column updated_at timestamptz default now();
create table public.design_versoes (id uuid primary key default gen_random_uuid(), deliverable_id uuid, numero int, enviada_em timestamptz,
  designer_id uuid, estado text);
create table public.gravacoes (id uuid primary key default gen_random_uuid(), client_id uuid, nome text, videomaker_id uuid, data_gravacao date,
  status text, situacao text, deleted_at timestamptz, archived_at timestamptz, concluida_em timestamptz);
create table public.eventos_dominio (id uuid primary key default gen_random_uuid(), tipo text, chave text unique, client_id uuid,
  alvo_tipo text, alvo_id uuid, payload jsonb, processado_em timestamptz);
create or replace function public.sou_equipe() returns boolean language sql stable security definer set search_path = public as
$$ select coalesce((select papel in ('admin', 'coordenador') from perfis where id = auth.uid()), false) $$;
create or replace function public.sou_equipe_interna() returns boolean language sql stable security definer set search_path = public as
$$ select coalesce((select papel <> 'cliente' from perfis where id = auth.uid()), false) $$;
-- a guarda que a zzz399 injeta (para o teste de "corpo no ar com mudanças de fora do repo")
create or replace function public.exige_nao_parceira() returns void language sql stable as $$ select $$;
create or replace function public.agencias_uid() returns uuid language sql stable as $$ select auth.uid() $$;
