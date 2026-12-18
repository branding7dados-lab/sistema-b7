-- zzz413: CLIENTE DESATIVADO NÃO GERA ATRASO (5.27.1)
-- Pedido: "colocar o cliente como inativo sem perder o que foi feito (fica salvo caso ele retorne), mas sem as
-- publicações aparecendo como atrasadas". Desativar (Clientes → ⋯ → Desativar cliente, só administração) já existia:
-- grava clientes.servico = 'pausado' ou 'cancelado' e não apaga nada. As telas passam a ignorar os itens desses
-- clientes pela situação ATUAL (js/database.js clientesInativos/semInativos; edge: idsClientesB7Ativos). Aqui, o
-- que roda no banco:
--   • public._cliente_ativo(uuid): a regra, num lugar só (sem cliente ou servico vazio/'ativo' = ativo);
--   • avisos por item de prazo e atraso (video.* / design.* prazo_amanha, prazo_hoje, atrasado*) de cliente
--     desativado não entram em eventos_dominio — gatilho antes do insert, que devolve null. Quem insere esses tipos
--     (_video_alertas_prazo / _design_alertas_prazo / video_verificar_alertas_prazo) já trata "nada inserido"
--     (returning id into evid → evid nulo → *_processar_evento(null) não acha e sai) e a chave não fica gravada:
--     reativou, o aviso volta a sair na próxima varredura;
--   • prazos_em_risco() ("vence hoje/amanhã e não começou": aviso das 9h, resumo da coordenação e Painel da
--     coordenação) deixa de fora o cliente desativado. Corpo igual ao de migration_prazos_em_risco.sql + o filtro;
--   • meu_dia() (contador do menu do perfil) e gestao_prazos() (Gestão → Prazos, "atrasadas hoje"): o aberto
--     atrasado só conta cliente ativo. Corpo igual ao de migration_perfil_status.sql e zzz388, só com o filtro.
-- Nada de RLS/permissão muda; nenhum dado é alterado. Sem begin/commit (zzz402+).

create or replace function public._cliente_ativo(p_client uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select p_client is null or coalesce((select coalesce(c.servico::text, 'ativo') = 'ativo' from public.clientes c where c.id = p_client), true)
$$;
revoke all on function public._cliente_ativo(uuid) from public, anon, authenticated;

create or replace function public._evento_cliente_inativo()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if new.client_id is not null
     and new.tipo ~ '^(video|design)\.(atrasado|prazo_)'
     and not public._cliente_ativo(new.client_id) then
    return null;   -- cliente desativado: o aviso de prazo/atraso não nasce
  end if;
  return new;
end $$;
revoke all on function public._evento_cliente_inativo() from public, anon, authenticated;

drop trigger if exists eventos_cliente_inativo on public.eventos_dominio;
create trigger eventos_cliente_inativo before insert on public.eventos_dominio
  for each row execute function public._evento_cliente_inativo();

create or replace function public.prazos_em_risco()
returns table(tipo text, id uuid, titulo text, client_id uuid, cliente text, prazo date, responsavel uuid, responsavel_nome text, motivo text, link text)
language sql stable security definer set search_path to 'public' as $$
  with h as (select public.notif_hoje() as hoje)
  select 'design', d.id, d.titulo, d.client_id, c.nome, d.prazo, d.designer_id, p.nome,
         case when d.designer_id is null then 'ninguém pegou' else 'ainda não começou' end, '#/design/' || d.id
    from public.design_deliverables d cross join h
    left join public.clientes c on c.id = d.client_id
    left join public.perfis p on p.id = d.designer_id
   where d.deleted_at is null and d.prazo between h.hoje and h.hoje + 1
     and (d.status = 'aguardando_producao'
          or (d.status = 'em_criacao' and not exists (select 1 from public.design_versoes v where v.deliverable_id = d.id)))
     and public._cliente_ativo(d.client_id)   -- zzz413
  union all
  select 'video', d.id, d.titulo, d.client_id, c.nome, d.prazo, d.videomaker_id, p.nome,
         case when d.videomaker_id is null then 'ninguém pegou' else 'ainda não começou' end, '#/video'
    from public.demandas_edicao d cross join h
    left join public.clientes c on c.id = d.client_id
    left join public.perfis p on p.id = d.videomaker_id
   where d.deleted_at is null and d.prazo between h.hoje and h.hoje + 1 and d.editing_status = 'pendente'
     and public._cliente_ativo(d.client_id)   -- zzz413
  union all
  select 'post', ct.id, coalesce(nullif(ct.titulo, ''), 'Post sem título'), ct.client_id, c.nome, ct.data_postagem, null::uuid, null::text,
         'sai amanhã e está em ' || ct.status, '#/linha/' || ct.linha_id
    from public.conteudos ct cross join h
    left join public.clientes c on c.id = ct.client_id
   where ct.deleted_at is null and ct.archived_at is null and ct.data_postagem = h.hoje + 1
     and ct.status in ('Ideia', 'Em criação', 'Em revisão')
     and public._cliente_ativo(ct.client_id)   -- zzz413
$$;
revoke all on function public.prazos_em_risco() from public, anon, authenticated;


create or replace function public.meu_dia()
returns jsonb language sql stable security definer set search_path = public as $$
  with hoje as (select public.notif_hoje() d),
  meus as (   -- zzz413: só de cliente ativo
    select prazo from public.demandas_edicao
     where videomaker_id = auth.uid() and deleted_at is null and editing_status in ('pendente', 'em_edicao', 'correcao')
       and public._cliente_ativo(client_id)
    union all
    select prazo from public.design_deliverables
     where designer_id = auth.uid() and deleted_at is null and status in ('aguardando_producao', 'em_criacao', 'ajustes', 'ajustes_cliente')
       and public._cliente_ativo(client_id)
  )
  select case when auth.uid() is null or not public.sou_equipe_interna() then '{}'::jsonb else jsonb_build_object(
    'abertas', (select count(*) from meus),
    'hoje', (select count(*) from meus, hoje where prazo = hoje.d),
    'atrasadas', (select count(*) from meus, hoje where prazo < hoje.d),
    'gravacoes', (select count(*) from public.gravacoes g, hoje where g.deleted_at is null and g.data_gravacao = hoje.d
                    and coalesce(g.status, '') <> 'Cancelada' and (g.videomaker_id = auth.uid() or public.sou_equipe()))
  ) end
$$;
revoke execute on function public.meu_dia() from public, anon;
grant execute on function public.meu_dia() to authenticated;

create or replace function public.gestao_prazos(p_meses int default 6)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare hoje date := public.notif_hoje(); n int := greatest(1, least(coalesce(p_meses, 6), 12)); ini date; ini_ts timestamptz;
begin
  if not public.sou_admin() then raise exception 'Só a administração abre a Gestão.' using errcode = '42501'; end if;
  ini := (date_trunc('month', hoje) - make_interval(months => n - 1))::date;
  ini_ts := ini::timestamp at time zone 'America/Sao_Paulo';   -- começo do mês no horário de Brasília
  return (with
  meses as (select to_char(m, 'YYYY-MM') mes from generate_series(ini, date_trunc('month', hoje), interval '1 month') m),
  ent as (   -- cada entrega: de quem, de qual cliente, quando foi pedida e entregue, prazo e versões
    select d.designer_id pid, d.client_id, d.created_at criado, d.finalizado_em entregue, d.prazo, greatest(coalesce(d.versao_atual, 1), 1) versoes
      from public.design_deliverables d where d.deleted_at is null and d.status = 'finalizado' and d.finalizado_em >= ini_ts
    union all
    select v.videomaker_id, v.client_id, v.created_at, v.entregue_em, v.prazo, null
      from public.demandas_edicao v where v.deleted_at is null and v.editing_status = 'entregue' and v.entregue_em >= ini_ts),
  ent2 as (select e.*, to_char(e.entregue at time zone 'America/Sao_Paulo', 'YYYY-MM') mes,
             (e.prazo is not null) com_prazo, (e.prazo is not null and (e.entregue at time zone 'America/Sao_Paulo')::date <= e.prazo) no_prazo from ent e),
  abertas as (   -- zzz413: atrasado só de cliente ativo
    select x.pid, x.client_id from (
      select d.designer_id pid, d.client_id from public.design_deliverables d
       where d.deleted_at is null and d.prazo < hoje and d.status not in ('finalizado','aprovado_cliente')
      union all
      select v.videomaker_id, v.client_id from public.demandas_edicao v
       where v.deleted_at is null and v.prazo < hoje and v.editing_status not in ('entregue','descartado','standby')) x
     where public._cliente_ativo(x.client_id)),
  apr as (
    select a.client_id, to_char(a.enviado_em at time zone 'America/Sao_Paulo', 'YYYY-MM') mes, count(*) enviadas,
           count(*) filter (where a.situacao in ('ajustes','recusado')) ajustes
      from public.aprovacoes a where a.deleted_at is null and a.situacao not in ('substituido','cancelado') and a.enviado_em >= ini_ts group by 1, 2),
  pm as (
    select e.pid, e.mes, count(*) entregas, round(100.0 * count(*) filter (where e.no_prazo) / nullif(count(*) filter (where e.com_prazo), 0))::int no_prazo_pct,
           round(avg(extract(epoch from (e.entregue - e.criado)) / 86400.0)::numeric, 1) dias, round(avg(e.versoes)::numeric, 1) versoes
      from ent2 e where e.pid is not null group by 1, 2),
  cm as (
    select e.client_id, e.mes, count(*) entregas, round(100.0 * count(*) filter (where e.no_prazo) / nullif(count(*) filter (where e.com_prazo), 0))::int no_prazo_pct,
           round(avg(extract(epoch from (e.entregue - e.criado)) / 86400.0)::numeric, 1) dias
      from ent2 e group by 1, 2),
  pes as (
    select p.id, p.nome, p.avatar_url foto, coalesce(p.funcao, p.papel) funcao,
      (select count(*) from abertas a where a.pid = p.id) atrasados_hoje,
      (select jsonb_agg(jsonb_build_object('mes', m.mes, 'entregas', coalesce(pm.entregas, 0), 'no_prazo_pct', pm.no_prazo_pct, 'dias', pm.dias, 'versoes', pm.versoes) order by m.mes)
         from meses m left join pm on pm.pid = p.id and pm.mes = m.mes) meses
      from public.perfis p
     where p.papel <> 'cliente' and (exists (select 1 from pm where pm.pid = p.id) or exists (select 1 from abertas a where a.pid = p.id))),
  cli as (
    select c.id, c.nome, c.logo_url logo,
      (select count(*) from abertas a where a.client_id = c.id) atrasados_hoje,
      (select jsonb_agg(jsonb_build_object('mes', m.mes, 'entregas', coalesce(cm.entregas, 0), 'no_prazo_pct', cm.no_prazo_pct, 'dias', cm.dias,
          'ajustes_pct', case when coalesce(apr.enviadas, 0) > 0 then round(100.0 * apr.ajustes / apr.enviadas)::int end) order by m.mes)
         from meses m left join cm on cm.client_id = c.id and cm.mes = m.mes left join apr on apr.client_id = c.id and apr.mes = m.mes) meses
      from public.clientes c
     where c.deleted_at is null and not coalesce(c.teste, false)
       and (exists (select 1 from cm where cm.client_id = c.id) or exists (select 1 from abertas a where a.client_id = c.id) or exists (select 1 from apr where apr.client_id = c.id)))
  select jsonb_build_object('meses', (select jsonb_agg(mes order by mes) from meses),
    'pessoas', (select coalesce(jsonb_agg(to_jsonb(pes) order by pes.nome), '[]'::jsonb) from pes),
    'clientes', (select coalesce(jsonb_agg(to_jsonb(cli) order by cli.nome), '[]'::jsonb) from cli)));
end $$;
revoke all on function public.gestao_prazos(int) from public, anon;
grant execute on function public.gestao_prazos(int) to authenticated;
