-- zzz413: CLIENTE DESATIVADO NÃO GERA ATRASO (5.27.1)
-- Pedido: "colocar o cliente como inativo sem perder o que foi feito (fica salvo caso ele retorne), mas sem as
-- publicações aparecendo como atrasadas" — em todas as telas. Desativar (Clientes → ⋯ → Desativar cliente, só
-- administração) já existia: grava clientes.servico = 'pausado' ou 'cancelado' e não apaga nada. As telas passam a
-- ignorar os itens desses clientes pela situação ATUAL (js/database.js clientesInativos/semInativos; edge:
-- idsClientesB7Ativos). Aqui, o que roda no banco:
--   • trava (md5 do corpo): cada função copiada só é trocada se o corpo em produção for o mesmo do repo (ou já
--     for o desta migração); senão a migração inteira aborta, nomeando a função;
--   • public._cliente_ativo(uuid): a regra, num lugar só (sem cliente ou servico vazio/'ativo' = ativo);
--   • avisos por item de prazo e atraso (video.* / design.* prazo_amanha, prazo_hoje, atrasado*) de cliente
--     desativado não entram em eventos_dominio — gatilho antes do insert, que devolve null. Quem insere esses tipos
--     (_video_alertas_prazo / _design_alertas_prazo / video_verificar_alertas_prazo) já trata "nada inserido"
--     (returning id into evid → evid nulo → *_processar_evento(null) não acha e sai) e a chave não fica gravada:
--     reativou, o aviso volta a sair na próxima varredura;
--   • com o mesmo filtro (corpo igual ao do repo + o filtro; o entregue/histórico continua contando):
--       prazos_em_risco()            "vence hoje/amanhã e não começou" (aviso das 9h, resumo, Painel da coordenação)
--       meu_dia()                    contador do menu do perfil
--       gestao_prazos()              Gestão → Prazos, "atrasadas hoje"
--       gestao_colaboradores()       Gestão → Equipe: na mão, atrasados, vencem, parados, pendências, sem dono
--       relatorio_mes()              atrasadas/atrasados em aberto por pessoa
--       widget_hoje()                widget do celular (prazos, atrasos, gravações, publicações)
--       _notif_resumo_diario()       push "Resumo do dia"
--       agencia_semana_dados()       resumo semanal da IA (atrasadas e "clientes que pedem atenção")
--       _producao_alertas_lembretes() gravação amanhã com roteiro aberto, gravação sem conclusão, conteúdo parado na revisão
--       _design_alertas_parados()    design parado na revisão / esperando o cliente
-- Nada de RLS/permissão muda (create or replace mantém os grants); nenhum dado é alterado. Sem begin/commit (zzz402+).

-- Trava: só troca uma função se o corpo em produção for EXATAMENTE o do repo que serviu de base (md5 do prosrc)
-- ou já for o desta migração (rodar de novo não faz nada de diferente). Senão, aborta tudo antes de mudar qualquer coisa.
do $trava$
declare f record; atual text;
begin
  for f in select * from (values
    ('public.prazos_em_risco()', '354ee4cabc54509d16665bf723f6c08d', '39dfebc67d5019d88df58b52738961ba'),
    ('public.meu_dia()', 'd2e7bad73f9c0f9704f30a936d3b0474', 'e9ab6bab011412b2a3b36b497ce19ba7'),
    ('public.gestao_prazos(integer)', 'ac1eb650d954d46b999f1c34a58c1989', 'a5a4fd8ee9f2e8c2c9c93dd1442640a0'),
    ('public.gestao_colaboradores(date,date)', '65f13479deb02852def2cc4c334920d0', 'b25a61b2075ccf7dcab8c9bb3645ce25'),
    ('public.relatorio_mes(integer,integer)', '9f3f4cb5bc3747280f1eae4c2611a20f', 'aa58a6b81aff976a3a02d5d021f856f9'),
    ('public.widget_hoje(text)', 'b85c8959b66a4da82e6d66fa2f540a97', '400ccb9f4c72f869d66f3e8f44ae04e3'),
    ('public._notif_resumo_diario()', 'e619707448702c2bf44d936e4ee96d0b', 'f984da8309d997baaf3322ba7d85018a'),
    ('public.agencia_semana_dados()', '396582326131bba6f9d42e7ece76b400', '17e836c7813d676a8d5a19caa83bd828'),
    ('public._producao_alertas_lembretes()', 'bdccc886ef2f200609bc7a527c0b2acb', '8f42944fccee2c2f6b8e91ecb96b389d'),
    ('public._design_alertas_parados()', '9a96e32f690039ed0628060ed2a95930', '01d1ab7750a7fc2aba3a859f20ef75da')
  ) v(sig, antes, depois) loop
    if to_regprocedure(f.sig) is null then
      raise exception 'zzz413: % não existe em produção — conferir antes', f.sig;
    end if;
    select md5(p.prosrc) into atual from pg_proc p where p.oid = to_regprocedure(f.sig);
    if atual is distinct from f.antes and atual is distinct from f.depois then
      raise exception 'zzz413: corpo de % em produção difere do repo — conferir antes', f.sig;
    end if;
  end loop;
end $trava$;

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

-- public.prazos_em_risco() (de migration_prazos_em_risco.sql)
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

-- public.meu_dia() (de migration_perfil_status.sql)
create or replace function public.meu_dia()
returns jsonb language sql stable security definer set search_path = public as $$
  with hoje as (select public.notif_hoje() d),
  meus as (
    select prazo from public.demandas_edicao
     where videomaker_id = auth.uid() and deleted_at is null and editing_status in ('pendente', 'em_edicao', 'correcao')
       and public._cliente_ativo(client_id)   -- zzz413
    union all
    select prazo from public.design_deliverables
     where designer_id = auth.uid() and deleted_at is null and status in ('aguardando_producao', 'em_criacao', 'ajustes', 'ajustes_cliente')
       and public._cliente_ativo(client_id)   -- zzz413
  )
  select case when auth.uid() is null or not public.sou_equipe_interna() then '{}'::jsonb else jsonb_build_object(
    'abertas', (select count(*) from meus),
    'hoje', (select count(*) from meus, hoje where prazo = hoje.d),
    'atrasadas', (select count(*) from meus, hoje where prazo < hoje.d),
    'gravacoes', (select count(*) from public.gravacoes g, hoje where g.deleted_at is null and g.data_gravacao = hoje.d
                    and coalesce(g.status, '') <> 'Cancelada' and (g.videomaker_id = auth.uid() or public.sou_equipe()))
  ) end
$$;

-- public.gestao_prazos(integer) (de zzz388_gestao_contratado_riscos_prazos.sql)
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
  abertas as (
    select x.pid, x.client_id from (
      select d.designer_id pid, d.client_id from public.design_deliverables d
       where d.deleted_at is null and d.prazo < hoje and d.status not in ('finalizado','aprovado_cliente')
      union all
      select v.videomaker_id, v.client_id from public.demandas_edicao v
       where v.deleted_at is null and v.prazo < hoje and v.editing_status not in ('entregue','descartado','standby')) x
     where public._cliente_ativo(x.client_id)),   -- zzz413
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

-- public.gestao_colaboradores(date,date) (de migration_gestao_colaboradores.sql)
create or replace function public.gestao_colaboradores(p_de date default null, p_ate date default null)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  de date; ate date; semana0 date;
  res jsonb;
begin
  if not public.sou_admin() then raise exception 'Só o administrador abre a gestão da equipe.' using errcode = '42501'; end if;
  ate := coalesce(p_ate, hoje);
  de := coalesce(p_de, date_trunc('month', hoje)::date);
  if de > ate then de := ate; end if;
  semana0 := (date_trunc('week', hoje)::date) - 49;   -- 8 semanas, a atual por último

  with pessoas as (
    select p.id, p.nome, p.avatar_url, p.papel, p.funcao, coalesce(p.funcoes_adicionais, '{}') funcoes_adicionais,
           p.superadmin, coalesce(p.last_seen_at, p.last_login_at, p.ultimo_acesso) visto,
           case when p.parceiro then 'parceiro' else 'colaborador' end grupo
      from perfis p where p.papel <> 'cliente' and p.estado = 'ativa'
  ),
  vid as (
    select d.id, d.videomaker_id pid, d.titulo, d.codigo, d.prazo, d.editing_status st, d.updated_at, d.standby_revisar_em,
           (d.entregue_em at time zone 'America/Sao_Paulo')::date entregue, c.nome cliente,
           public._cliente_ativo(d.client_id) ativo   -- zzz413: o aberto só conta cliente ativo; o entregue fica
      from demandas_edicao d left join clientes c on c.id = d.client_id
     where d.deleted_at is null and d.editing_status <> 'descartado' and coalesce(c.teste, false) = false
  ),
  des as (
    select d.id, d.designer_id pid, d.titulo, d.tipo, d.prazo, d.status st, d.updated_at, d.created_at,
           (d.finalizado_em at time zone 'America/Sao_Paulo')::date finalizado, c.nome cliente,
           public._cliente_ativo(d.client_id) ativo   -- zzz413
      from design_deliverables d left join clientes c on c.id = d.client_id
     where d.deleted_at is null and coalesce(c.teste, false) = false
  ),
  grav as (
    select g.id, g.videomaker_id pid, g.nome, g.data_gravacao, g.status,
           (coalesce(g.concluida_em, g.gravada_em) at time zone 'America/Sao_Paulo')::date feita, c.nome cliente
      from gravacoes g left join clientes c on c.id = g.client_id
     where g.deleted_at is null and coalesce(c.teste, false) = false
  ),
  pend as (
    -- o que está na mão de cada um, com o motivo de chamar atenção
    select pid, jsonb_agg(x order by ord, prazo nulls last) itens from (
      select v.pid, 'video' tipo, v.id, coalesce(nullif(v.titulo, ''), v.codigo, 'Vídeo') titulo, v.cliente, v.prazo, v.st status,
             '#/video/' || v.id link,
             case when v.st = 'standby' then 'standby'
                  when v.prazo < hoje then 'atrasado'
                  when v.prazo <= hoje + 2 then 'vence'
                  when v.st = 'em_edicao' and v.updated_at < now() - interval '7 days' then 'parado'
                  when v.prazo is null then 'sem_prazo' else 'ok' end motivo,
             case when v.prazo < hoje then 0 when v.prazo <= hoje + 2 then 1 when v.st = 'standby' then 3 else 2 end ord,
             (hoje - v.prazo) dias_atraso,
             (extract(epoch from now() - v.updated_at) / 86400)::int dias_parado
        from vid v where v.pid is not null and v.ativo and v.st in ('pendente', 'em_edicao', 'correcao', 'standby')
      union all
      select d.pid, 'design', d.id, coalesce(nullif(d.titulo, ''), 'Peça'), d.cliente, d.prazo, d.st, '#/design/' || d.id,
             case when d.prazo < hoje then 'atrasado'
                  when d.prazo <= hoje + 2 then 'vence'
                  when d.updated_at < now() - interval '7 days' then 'parado'
                  else 'ok' end,
             case when d.prazo < hoje then 0 when d.prazo <= hoje + 2 then 1 else 2 end,
             (hoje - d.prazo), (extract(epoch from now() - d.updated_at) / 86400)::int
        from des d where d.pid is not null and d.ativo and d.st in ('aguardando_producao', 'em_criacao', 'ajustes', 'ajustes_cliente')
    ) x group by pid
  ),
  por_pessoa as (
    select p.*,
      jsonb_build_object(
        'entregues', (select count(*) from vid where pid = p.id and st = 'entregue' and entregue between de and ate),
        'no_prazo', (select count(*) from vid where pid = p.id and st = 'entregue' and entregue between de and ate and (prazo is null or entregue <= prazo)),
        'na_mao', (select count(*) from vid where pid = p.id and ativo and st in ('pendente', 'em_edicao', 'correcao')),
        'atrasados', (select count(*) from vid where pid = p.id and ativo and st in ('pendente', 'em_edicao', 'correcao') and prazo < hoje),
        'vencem7', (select count(*) from vid where pid = p.id and ativo and st in ('pendente', 'em_edicao', 'correcao') and prazo between hoje and hoje + 7),
        'com_cliente', (select count(*) from vid where pid = p.id and st = 'aguardando_aprovacao'),
        'standby', (select count(*) from vid where pid = p.id and st = 'standby'),
        'ajustes', (select count(*) from demandas_edicao_eventos e join demandas_edicao d on d.id = e.demanda_id
                     where d.videomaker_id = p.id and e.para_status = 'correcao'
                       and (e.created_at at time zone 'America/Sao_Paulo')::date between de and ate)
      ) video,
      jsonb_build_object(
        'entregues', (select count(*) from des where pid = p.id and st in ('finalizado', 'aprovado_cliente') and finalizado between de and ate),
        'na_mao', (select count(*) from des where pid = p.id and ativo and st in ('aguardando_producao', 'em_criacao', 'ajustes', 'ajustes_cliente')),
        'atrasados', (select count(*) from des where pid = p.id and ativo and st in ('aguardando_producao', 'em_criacao', 'ajustes', 'ajustes_cliente') and prazo < hoje),
        'parados', (select count(*) from des where pid = p.id and ativo and st in ('aguardando_producao', 'em_criacao', 'ajustes', 'ajustes_cliente') and updated_at < now() - interval '7 days'),
        'com_cliente', (select count(*) from des where pid = p.id and st in ('aguardando_cliente', 'aprovado_interno', 'revisao_interna')),
        'ajustes', (select count(*) from design_versoes v where v.designer_id = p.id and v.estado = 'ajuste_solicitado'
                     and (v.updated_at at time zone 'America/Sao_Paulo')::date between de and ate)
      ) design,
      jsonb_build_object(
        'feitas', (select count(*) from grav where pid = p.id and feita between de and ate),
        'itens', (select count(*) from gravacao_itens i where i.gravado_por = p.id and i.removido_em is null and i.gravado
                   and (i.gravado_em at time zone 'America/Sao_Paulo')::date between de and ate),
        'proximas', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome, 'cliente', g.cliente, 'data', g.data_gravacao) order by g.data_gravacao), '[]')
                       from grav g where g.pid = p.id and g.data_gravacao between hoje and hoje + 7 and coalesce(g.status, '') <> 'Cancelada' and g.feita is null)
      ) gravacoes,
      (select jsonb_agg(n order by s) from (
         select s, (select count(*) from vid where pid = p.id and st = 'entregue' and entregue >= s and entregue < s + 7)
                 + (select count(*) from des where pid = p.id and st in ('finalizado', 'aprovado_cliente') and finalizado >= s and finalizado < s + 7) n
           from generate_series(0, 7) k, lateral (select semana0 + k * 7 s) z) w) serie,
      (select jsonb_build_object('tipo', a.tipo, 'fim', a.fim) from equipe_ausencias a
        where a.perfil_id = p.id and a.cancelado_em is null and hoje between a.inicio and a.fim limit 1) ausencia,
      coalesce((select itens from pend where pend.pid = p.id), '[]') pendencias
    from pessoas p
  )
  select jsonb_build_object(
    'hoje', hoje, 'de', de, 'ate', ate, 'semana0', semana0,
    'sem_dono', jsonb_build_object(
      'video', (select count(*) from vid where pid is null and ativo and st in ('pendente', 'em_edicao', 'correcao')),
      'design', (select count(*) from des where pid is null and ativo and st in ('aguardando_producao', 'em_criacao', 'ajustes', 'ajustes_cliente'))),
    'pessoas', coalesce(jsonb_agg(jsonb_build_object(
      'id', id, 'nome', nome, 'avatar_url', avatar_url, 'papel', papel, 'funcao', funcao, 'funcoes_adicionais', funcoes_adicionais,
      'superadmin', superadmin, 'visto', visto, 'grupo', grupo, 'video', video, 'design', design, 'gravacoes', gravacoes,
      'serie', serie, 'ausencia', ausencia, 'pendencias', pendencias) order by grupo desc, nome), '[]'))
  into res from por_pessoa;
  return res;
end;
$$;

-- public.relatorio_mes(integer,integer) (de migration_relatorio_mes.sql)
create or replace function public.relatorio_mes(p_ano int, p_mes int)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare ini date; fim date; hoje date := public.notif_hoje(); pessoas jsonb; clientes jsonb;
begin
  if not public.sou_equipe() then raise exception 'Só a coordenação e a administração veem o relatório.' using errcode = '42501'; end if;
  if p_mes not between 1 and 12 or p_ano not between 2020 and 2100 then raise exception 'Mês inválido.'; end if;
  ini := make_date(p_ano, p_mes, 1); fim := (ini + interval '1 month')::date;

  with de as (
    select d.designer_id pid, count(*) entregues,
           count(*) filter (where d.prazo is not null and (d.finalizado_em at time zone 'America/Sao_Paulo')::date <= d.prazo) no_prazo,
           count(*) filter (where d.prazo is not null) com_prazo,
           round(avg(greatest(coalesce(d.versao_atual, 1), 1))::numeric, 1) versoes
      from public.design_deliverables d
     where d.deleted_at is null and d.designer_id is not null
       and d.finalizado_em >= ini and d.finalizado_em < fim
     group by 1),
  da as (select designer_id pid, count(*) n from public.design_deliverables
          where deleted_at is null and designer_id is not null and prazo < hoje
            and status not in ('finalizado', 'aprovado_cliente') and public._cliente_ativo(client_id) group by 1),   -- zzz413
  ve as (
    select v.videomaker_id pid, count(*) entregues,
           count(*) filter (where v.prazo is not null and (v.entregue_em at time zone 'America/Sao_Paulo')::date <= v.prazo) no_prazo,
           count(*) filter (where v.prazo is not null) com_prazo
      from public.demandas_edicao v
     where v.deleted_at is null and v.videomaker_id is not null and v.editing_status = 'entregue'
       and v.entregue_em >= ini and v.entregue_em < fim
     group by 1),
  va as (select videomaker_id pid, count(*) n from public.demandas_edicao
          where deleted_at is null and videomaker_id is not null and prazo < hoje
            and editing_status not in ('entregue', 'descartado') and public._cliente_ativo(client_id) group by 1)   -- zzz413
  select coalesce(jsonb_agg(x order by (x->>'entregues')::int desc, x->>'nome'), '[]'::jsonb) into pessoas from (
    select jsonb_build_object('id', p.id, 'nome', p.nome, 'funcao', coalesce(p.funcao, p.papel), 'foto', p.avatar_url,
      'artes', coalesce(de.entregues, 0), 'artes_no_prazo', coalesce(de.no_prazo, 0), 'artes_com_prazo', coalesce(de.com_prazo, 0),
      'versoes_por_arte', de.versoes, 'artes_atrasadas_abertas', coalesce(da.n, 0),
      'videos', coalesce(ve.entregues, 0), 'videos_no_prazo', coalesce(ve.no_prazo, 0), 'videos_com_prazo', coalesce(ve.com_prazo, 0),
      'videos_atrasados_abertos', coalesce(va.n, 0),
      'entregues', coalesce(de.entregues, 0) + coalesce(ve.entregues, 0)) x
      from public.perfis p
      left join de on de.pid = p.id left join da on da.pid = p.id
      left join ve on ve.pid = p.id left join va on va.pid = p.id
     where p.papel <> 'cliente'
       and (de.pid is not null or da.pid is not null or ve.pid is not null or va.pid is not null)) s;

  with ct as (
    select client_id cid, count(*) planejados, count(*) filter (where status = 'Publicado') publicados
      from public.conteudos where deleted_at is null and archived_at is null
       and data_postagem >= ini and data_postagem < fim group by 1),
  ar as (
    select client_id cid, count(*) entregues,
           count(*) filter (where prazo is not null and (finalizado_em at time zone 'America/Sao_Paulo')::date > prazo) atrasadas
      from public.design_deliverables where deleted_at is null and finalizado_em >= ini and finalizado_em < fim group by 1),
  vi as (
    select client_id cid, count(*) entregues,
           count(*) filter (where prazo is not null and (entregue_em at time zone 'America/Sao_Paulo')::date > prazo) atrasados
      from public.demandas_edicao where deleted_at is null and editing_status = 'entregue'
       and entregue_em >= ini and entregue_em < fim group by 1),
  ap as (
    select client_id cid, count(*) enviadas,
           count(*) filter (where situacao = 'aprovado') aprovadas,
           count(*) filter (where situacao in ('ajustes', 'recusado')) ajustes,
           round(avg(extract(epoch from decidido_em - enviado_em) / 3600) filter (where decidido_em is not null and origem_decisao is distinct from 'externa' and decidido_em > enviado_em)::numeric, 1) horas
      from public.aprovacoes where deleted_at is null and situacao not in ('substituido', 'cancelado')
       and enviado_em >= ini and enviado_em < fim group by 1)
  select coalesce(jsonb_agg(x order by x->>'nome'), '[]'::jsonb) into clientes from (
    select jsonb_build_object('id', c.id, 'nome', c.nome, 'logo', c.logo_url,
      'planejados', coalesce(ct.planejados, 0), 'publicados', coalesce(ct.publicados, 0),
      'artes', coalesce(ar.entregues, 0), 'artes_atrasadas', coalesce(ar.atrasadas, 0),
      'videos', coalesce(vi.entregues, 0), 'videos_atrasados', coalesce(vi.atrasados, 0),
      'aprov_enviadas', coalesce(ap.enviadas, 0), 'aprov_aprovadas', coalesce(ap.aprovadas, 0),
      'aprov_ajustes', coalesce(ap.ajustes, 0), 'resposta_horas', ap.horas) x
      from public.clientes c
      left join ct on ct.cid = c.id left join ar on ar.cid = c.id
      left join vi on vi.cid = c.id left join ap on ap.cid = c.id
     where c.deleted_at is null and coalesce(c.teste, false) = false
       and (ct.cid is not null or ar.cid is not null or vi.cid is not null or ap.cid is not null)) s;

  return jsonb_build_object('ano', p_ano, 'mes', p_mes, 'pessoas', pessoas, 'clientes', clientes);
end $$;

-- public.widget_hoje(text) (de migration_widget_hoje.sql)
create or replace function public.widget_hoje(p_chave text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  t record; p record; hoje date := public.notif_hoje();
  gestao boolean; funcoes text[];
  n_prazos integer; n_atras integer; n_grav integer; n_pub integer := null; n_atras_op integer := null;
  prox record; tem_prox boolean := false;
begin
  if coalesce(length(p_chave), 0) < 32 then return null; end if;
  select * into t from public.widget_tokens where hash = encode(digest(p_chave, 'sha256'), 'hex');
  if not found then return null; end if;
  select pf.id, pf.nome, pf.papel, pf.estado,
         array(select f.funcao from public.perfis_funcoes_extra f where f.perfil_id = pf.id) || pf.papel as funcoes
    into p from public.perfis pf where pf.id = t.perfil_id;
  if not found or p.estado <> 'ativa' then return null; end if;
  update public.widget_tokens set usado_em = now() where id = t.id;
  funcoes := p.funcoes;
  gestao := funcoes && array['admin', 'coordenador'];

  select (select count(*) from public.demandas_edicao d
            left join public.clientes c on c.id = d.client_id
           where d.deleted_at is null and d.editing_status not in ('entregue', 'descartado')
             and d.prazo = hoje and d.videomaker_id = p.id and not coalesce(c.teste, false) and public._cliente_ativo(c.id))
       + (select count(*) from public.design_deliverables dd
            left join public.clientes c on c.id = dd.client_id
           where dd.deleted_at is null and dd.status not in ('finalizado', 'aprovado_cliente')
             and dd.prazo = hoje and dd.designer_id = p.id and not coalesce(c.teste, false) and public._cliente_ativo(c.id))
    into n_prazos;

  select (select count(*) from public.demandas_edicao d
            left join public.clientes c on c.id = d.client_id
           where d.deleted_at is null and d.editing_status not in ('entregue', 'descartado')
             and d.prazo < hoje and d.videomaker_id = p.id and not coalesce(c.teste, false) and public._cliente_ativo(c.id))
       + (select count(*) from public.design_deliverables dd
            left join public.clientes c on c.id = dd.client_id
           where dd.deleted_at is null and dd.status not in ('finalizado', 'aprovado_cliente')
             and dd.prazo < hoje and dd.designer_id = p.id and not coalesce(c.teste, false) and public._cliente_ativo(c.id))
    into n_atras;

  select count(*) into n_grav
    from public.gravacoes_ocorrencias o
    join public.gravacoes g on g.id = o.gravacao_id and g.deleted_at is null
    left join public.clientes c on c.id = g.client_id
   where o.atual and o.status = 'marcada'
     and (o.inicio at time zone 'America/Sao_Paulo')::date = hoje
     and not coalesce(c.teste, false) and public._cliente_ativo(c.id)
     and (gestao or g.videomaker_id = p.id or (g.videomaker_id is null and 'videomaker' = any(funcoes)));

  /* próxima gravação (de agora em diante, até amanhã) */
  select g.nome, c.nome as cliente, o.inicio, o.sem_horario
    into prox
    from public.gravacoes_ocorrencias o
    join public.gravacoes g on g.id = o.gravacao_id and g.deleted_at is null
    left join public.clientes c on c.id = g.client_id
   where o.atual and o.status = 'marcada'
     and o.inicio >= now() - interval '1 hour'
     and (o.inicio at time zone 'America/Sao_Paulo')::date <= hoje + 1
     and not coalesce(c.teste, false) and public._cliente_ativo(c.id)
     and (gestao or g.videomaker_id = p.id or (g.videomaker_id is null and 'videomaker' = any(funcoes)))
   order by o.inicio
   limit 1;
  tem_prox := found;

  if gestao then
    select count(*) into n_pub from public.conteudos ct
      left join public.clientes c on c.id = ct.client_id
     where ct.deleted_at is null and ct.archived_at is null
       and ct.data_postagem = hoje and coalesce(ct.status, '') <> 'Publicado'
       and not coalesce(c.teste, false) and public._cliente_ativo(c.id);
    select count(*) into n_atras_op from public.demandas_edicao d
      left join public.clientes c on c.id = d.client_id
     where d.deleted_at is null and d.editing_status not in ('entregue', 'descartado')
       and d.prazo < hoje and not coalesce(c.teste, false) and public._cliente_ativo(c.id);
  end if;

  return jsonb_build_object(
    'nome', split_part(coalesce(p.nome, ''), ' ', 1),
    'gestao', gestao,
    'hoje', hoje,
    'prazos_hoje', n_prazos,
    'atrasados', n_atras,
    'gravacoes_hoje', n_grav,
    'publicacoes_hoje', n_pub,
    'atrasados_operacao', n_atras_op,
    'proxima', case when not tem_prox then null else jsonb_build_object(
      'nome', prox.nome, 'cliente', prox.cliente,
      'quando', case when prox.sem_horario then to_char(prox.inicio at time zone 'America/Sao_Paulo', 'DD/MM')
                     else to_char(prox.inicio at time zone 'America/Sao_Paulo', 'DD/MM HH24:MI') end,
      'hoje', (prox.inicio at time zone 'America/Sao_Paulo')::date = hoje) end
  );
end;
$$;

-- public._notif_resumo_diario() (de migration_notificacoes_inteligentes.sql)
create or replace function public._notif_resumo_diario()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  p record; hoje date := public.notif_hoje(); evid uuid; criados integer := 0;
  n_prazos integer; n_grav integer; n_pub integer; n_atras integer; gestao boolean; operacional boolean;
  partes text[];
begin
  for p in
    select pf.id, pf.papel,
           array(select f.funcao from public.perfis_funcoes_extra f where f.perfil_id = pf.id) || pf.papel as funcoes
      from public.perfis pf
     where pf.estado = 'ativa' and pf.papel <> 'cliente'
       and public.notif_pref_ativa(pf.preferencias, 'resumo_diario')
  loop
    partes := '{}';
    gestao := p.funcoes && array['admin', 'coordenador'];
    operacional := p.funcoes && array['videomaker', 'designer', 'coordenador'];

    select (select count(*) from public.demandas_edicao d
             where d.deleted_at is null and d.editing_status not in ('entregue', 'descartado')
               and d.prazo = hoje and d.videomaker_id = p.id and public._cliente_ativo(d.client_id))   -- zzz413
         + (select count(*) from public.design_deliverables dd
             where dd.deleted_at is null and dd.status not in ('finalizado', 'aprovado_cliente')
               and dd.prazo = hoje and dd.designer_id = p.id and public._cliente_ativo(dd.client_id))
      into n_prazos;
    select count(*) into n_grav
      from public.gravacoes_ocorrencias o
      join public.gravacoes g on g.id = o.gravacao_id and g.deleted_at is null
     where o.atual and o.status = 'marcada'
       and (o.inicio at time zone 'America/Sao_Paulo')::date = hoje + 1 and public._cliente_ativo(g.client_id)
       and (g.videomaker_id = p.id or (g.videomaker_id is null and 'videomaker' = any(p.funcoes)));

    if n_prazos > 0 then
      partes := partes || (n_prazos || case when n_prazos = 1 then ' demanda com prazo hoje' else ' demandas com prazo hoje' end);
    end if;
    if n_grav > 0 then
      partes := partes || (n_grav || case when n_grav = 1 then ' gravação amanhã' else ' gravações amanhã' end);
    end if;

    if gestao then
      select count(*) into n_pub from public.conteudos c
       where c.deleted_at is null and c.archived_at is null
         and c.data_postagem = hoje and coalesce(c.status, '') <> 'Publicado' and public._cliente_ativo(c.client_id);
      select count(*) into n_atras from public.demandas_edicao d
       where d.deleted_at is null and d.editing_status not in ('entregue', 'descartado') and d.prazo < hoje and public._cliente_ativo(d.client_id);
      if n_pub > 0 then
        partes := partes || (n_pub || case when n_pub = 1 then ' publicação prevista para hoje' else ' publicações previstas para hoje' end);
      end if;
      if n_atras > 0 then
        partes := partes || (n_atras || case when n_atras = 1 then ' vídeo em atraso na operação' else ' vídeos em atraso na operação' end);
      end if;
    end if;

    if coalesce(array_length(partes, 1), 0) = 0 then continue; end if;

    insert into public.eventos_dominio (tipo, chave, alvo_tipo, alvo_id, payload, processado_em)
    values ('resumo.diario', 'resumo.diario:' || p.id || ':' || hoje::text, 'perfil', p.id,
            jsonb_build_object('partes', to_jsonb(partes)), now())
    on conflict (chave) do nothing
    returning id into evid;
    if evid is null then continue; end if;

    insert into public.notificacoes (evento_id, destinatario_id, tipo, titulo, mensagem, link)
    values (evid, p.id, 'resumo.diario', 'Resumo do dia — B7', array_to_string(partes, ' · ') || '.',
            case when operacional then '#/painel' else '#/' end)
    on conflict (evento_id, destinatario_id) do nothing;
    criados := criados + 1;
  end loop;
  return criados;
end;
$$;

-- public.agencia_semana_dados() (de migration_admin_ia_semana_redistribuicao.sql)
create or replace function public.agencia_semana_dados()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  v_video jsonb; v_design jsonb; v_cont jsonb; v_grav jsonb; v_carga jsonb; v_cli jsonb;
  v_abertas_video constant text[] := array['pendente', 'em_edicao', 'aguardando_aprovacao'];
begin
  if not public.sou_admin() then
    raise exception 'Só administrador vê o resumo da agência.' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'entregues_7d', count(*) filter (where entregue_em >= now() - interval '7 days'),
    'abertas', count(*) filter (where editing_status = any (v_abertas_video)),
    'atrasadas', count(*) filter (where editing_status = any (v_abertas_video) and prazo < hoje and public._cliente_ativo(client_id)),   -- zzz413
    'paradas_5d', count(*) filter (where editing_status in ('pendente', 'em_edicao') and updated_at < now() - interval '5 days'))
    into v_video from public.demandas_edicao where deleted_at is null;

  select jsonb_build_object(
    'finalizadas_7d', count(*) filter (where finalizado_em >= now() - interval '7 days'),
    'abertas', count(*) filter (where status <> 'finalizado'),
    'atrasadas', count(*) filter (where status <> 'finalizado' and prazo < hoje and public._cliente_ativo(client_id)),
    'paradas_5d', count(*) filter (where status in ('em_criacao', 'revisao_interna') and updated_at < now() - interval '5 days'))
    into v_design from public.design_deliverables where deleted_at is null;

  select jsonb_build_object(
    'publicados_7d', count(*) filter (where status = 'Publicado' and data_postagem between hoje - 6 and hoje),
    'programados_proximos_7d', count(*) filter (where status = 'Programado' and data_postagem between hoje and hoje + 7))
    into v_cont from public.conteudos where deleted_at is null and archived_at is null;

  select jsonb_build_object(
    'realizadas_7d', count(*) filter (where concluida_em >= now() - interval '7 days'),
    'proximas_7d', count(*) filter (where concluida_em is null and data_gravacao between hoje and hoje + 7))
    into v_grav from public.gravacoes where deleted_at is null and archived_at is null;

  select coalesce(jsonb_agg(x order by x ->> 'nome'), '[]'::jsonb) into v_carga from (
    select jsonb_build_object('nome', coalesce(nullif(btrim(p.nome), ''), p.username), 'funcao', coalesce(p.funcao, p.papel),
      'video', (select count(*) from public.demandas_edicao d where d.videomaker_id = p.id and d.deleted_at is null and d.editing_status = any (v_abertas_video)),
      'design', (select count(*) from public.design_deliverables g where g.designer_id = p.id and g.deleted_at is null and g.status <> 'finalizado'),
      'kanban', (select count(*) from public.kanban_demandas k where k.responsavel_id = p.id and k.deleted_at is null and k.arquivada_em is null and k.concluida_em is null)) x
      from public.perfis p where p.estado = 'ativa' and p.papel <> 'cliente') t
   where (x ->> 'video')::int + (x ->> 'design')::int + (x ->> 'kanban')::int > 0;

  select coalesce(jsonb_agg(jsonb_build_object('cliente', q.nome, 'video_atrasado', q.v, 'design_atrasado', q.g) order by q.v + q.g desc), '[]'::jsonb) into v_cli from (
    select t.nome, t.v, t.g from (
      select c.nome,
        (select count(*) from public.demandas_edicao d where d.client_id = c.id and d.deleted_at is null and d.editing_status = any (v_abertas_video) and d.prazo < hoje) v,
        (select count(*) from public.design_deliverables g where g.client_id = c.id and g.deleted_at is null and g.status <> 'finalizado' and g.prazo < hoje) g
        from public.clientes c where c.deleted_at is null and public._cliente_ativo(c.id)) t
     where t.v + t.g > 0 order by t.v + t.g desc limit 5) q;

  return jsonb_build_object('hoje', hoje, 'de', hoje - 6, 'video', v_video, 'design', v_design, 'conteudo', v_cont,
    'gravacoes', v_grav, 'carga', v_carga, 'clientes_atencao', v_cli);
end
$$;

-- public._producao_alertas_lembretes() (de migration_lembretes_producao.sql)
create or replace function public._producao_alertas_lembretes()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  hoje date := public.notif_hoje();
  r record; evid uuid; criados integer := 0;
  n integer; dias integer;
begin
  /* 1. gravação amanhã com roteiro em aberto — todo dia (gravação de
        sábado também precisa do aviso na sexta) */
  for r in
    with g as (
      select g.id, g.nome, g.client_id, g.videomaker_id,
             coalesce((select (o.inicio at time zone 'America/Sao_Paulo')::date
                         from public.gravacoes_ocorrencias o
                        where o.gravacao_id = g.id and o.atual and o.status = 'marcada'
                        limit 1), g.data_gravacao) as dia
        from public.gravacoes g
       where g.deleted_at is null and g.archived_at is null
         and coalesce(g.situacao, '') not in ('Gravada', 'Cancelada')
    )
    select g.*, c.nome as cliente,
           (select count(*) from public.roteiros t where t.recording_session_id = g.id and t.deleted_at is null) as total,
           (select count(*) from public.roteiros t where t.recording_session_id = g.id and t.deleted_at is null
               and coalesce(t.status, '') not in ('Pronto para gravar', 'Gravado')) as abertos
      from g left join public.clientes c on c.id = g.client_id
     where g.dia = hoje + 1 and public._cliente_ativo(g.client_id)   -- zzz413
  loop
    continue when r.total > 0 and r.abertos = 0;
    evid := null;
    insert into public.eventos_dominio (tipo, chave, alvo_tipo, alvo_id, payload, processado_em)
    values ('gravacao.roteiros_pendentes', 'gravacao.roteiros_pendentes:' || r.id || ':' || r.dia, 'gravacao', r.id,
            jsonb_build_object('total', r.total, 'abertos', r.abertos), now())
    on conflict (chave) do nothing
    returning id into evid;
    if evid is not null then
      criados := criados + public.notif_entregar(evid, 'gravacao.roteiros_pendentes',
        'Gravação amanhã com roteiro em aberto',
        public.notif_corta(coalesce(nullif(r.nome, ''), 'Gravação'), 60) || ' · ' ||
          case when r.total = 0 then 'nenhum roteiro cadastrado'
               when r.abertos = 1 then '1 de ' || r.total || ' roteiros ainda não está pronto'
               else r.abertos || ' de ' || r.total || ' roteiros ainda não estão prontos' end || '.',
        '#/gravacao/' || r.id, r.client_id,
        case when r.videomaker_id is null then null else array[r.videomaker_id] end, 'grav_lembretes',
        array['coordenador'], 'co_producao', 'adm_atrasos');
    end if;
  end loop;

  if extract(isodow from hoje) > 5 then return criados; end if;   -- o resto, só dia útil

  /* 2. gravação que já passou e não foi concluída nem cancelada */
  with g as (
    select coalesce((select (o.inicio at time zone 'America/Sao_Paulo')::date
                       from public.gravacoes_ocorrencias o
                      where o.gravacao_id = g.id and o.atual and o.status = 'marcada'
                      limit 1), g.data_gravacao) as dia
      from public.gravacoes g
     where g.deleted_at is null and g.archived_at is null
       and coalesce(g.situacao, '') in ('Agendada', 'Pendente') and public._cliente_ativo(g.client_id)
  )
  select count(*), max(hoje - dia) into n, dias from g where dia < hoje;

  if n > 0 then
    evid := null;
    insert into public.eventos_dominio (tipo, chave, alvo_tipo, payload, processado_em)
    values ('gravacao.sem_conclusao', 'gravacao.sem_conclusao:' || hoje::text, 'sistema',
            jsonb_build_object('gravacoes', n, 'dias', dias), now())
    on conflict (chave) do nothing
    returning id into evid;
    if evid is not null then
      criados := criados + public.notif_entregar(evid, 'gravacao.sem_conclusao', 'Gravação sem conclusão',
        n || case when n = 1 then ' gravação já passou e não foi marcada' else ' gravações já passaram e não foram marcadas' end ||
          ' como gravada ou cancelada · a mais antiga, ' || public.notif_ha_dias(dias) || '.',
        '#/gravacoes', null, null, null,
        array['coordenador'], 'co_producao', 'adm_atrasos');
    end if;
  end if;

  /* 3. conteúdo parado em revisão */
  select count(*), max(hoje - (c.updated_at at time zone 'America/Sao_Paulo')::date) into n, dias
    from public.conteudos c
   where c.deleted_at is null and c.archived_at is null and c.status = 'Em revisão' and public._cliente_ativo(c.client_id)
     and (c.updated_at at time zone 'America/Sao_Paulo')::date <= hoje - 3;

  if n > 0 then
    evid := null;
    insert into public.eventos_dominio (tipo, chave, alvo_tipo, payload, processado_em)
    values ('conteudo.revisao_parada', 'conteudo.revisao_parada:' || hoje::text, 'sistema',
            jsonb_build_object('conteudos', n, 'dias', dias), now())
    on conflict (chave) do nothing
    returning id into evid;
    if evid is not null then
      criados := criados + public.notif_entregar(evid, 'conteudo.revisao_parada', 'Conteúdo parado na revisão',
        n || case when n = 1 then ' conteúdo aguardando' else ' conteúdos aguardando' end ||
          ' revisão há 3 dias ou mais · o mais antigo, ' || public.notif_ha_dias(dias) || '.',
        '#/linhas', null, null, null,
        array['coordenador'], 'co_revisoes', 'adm_revisoes');
    end if;
  end if;

  return criados;
end;
$function$;

-- public._design_alertas_parados() (de migration_design_parados.sql)
create or replace function public._design_alertas_parados()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  hoje date := public.notif_hoje();
  n_rev integer; dias_rev integer; n_cli integer; dias_cli integer; nomes_cli text;
  evid uuid; criados integer := 0;
begin
  if extract(isodow from hoje) > 5 then return 0; end if;   -- só dia útil

  select count(*), max(hoje - (coalesce(v.enviada_em, d.updated_at) at time zone 'America/Sao_Paulo')::date)
    into n_rev, dias_rev
    from public.design_deliverables d
    left join public.design_versoes v on v.deliverable_id = d.id and v.numero = d.versao_atual
   where d.deleted_at is null and d.status = 'revisao_interna' and public._cliente_ativo(d.client_id)   -- zzz413
     and (coalesce(v.enviada_em, d.updated_at) at time zone 'America/Sao_Paulo')::date <= hoje - 3;

  if n_rev > 0 then
    evid := null;
    insert into public.eventos_dominio (tipo, chave, alvo_tipo, payload, processado_em)
    values ('design.revisao_parada', 'design.revisao_parada:' || hoje::text, 'sistema',
            jsonb_build_object('pecas', n_rev, 'dias', dias_rev), now())
    on conflict (chave) do nothing
    returning id into evid;
    if evid is not null then
      criados := criados + public.notif_entregar(evid, 'design.revisao_parada', 'Design parado na revisão',
        n_rev || case when n_rev = 1 then ' peça aguardando' else ' peças aguardando' end ||
          ' revisão há 3 dias ou mais · a mais antiga, ' || public.notif_ha_dias(dias_rev) || '.',
        '#/design?aba=revisao&limpar=1', null, null, null,
        array['coordenador'], 'co_revisoes', 'adm_revisoes');
    end if;
  end if;

  with paradas as (
    select d.id, c.nome as cliente,
           hoje - (coalesce(
             (select max(a.enviado_em) from public.aprovacoes a
               where a.tipo = 'design_versao' and a.alvo_id = d.id and a.deleted_at is null and a.situacao = 'pendente'),
             d.updated_at) at time zone 'America/Sao_Paulo')::date as dias
      from public.design_deliverables d
      left join public.clientes c on c.id = d.client_id
     where d.deleted_at is null and d.status = 'aguardando_cliente' and public._cliente_ativo(d.client_id)
  )
  select count(*), max(dias), string_agg(distinct cliente, ', ')
    into n_cli, dias_cli, nomes_cli
    from paradas where dias >= 3;

  if n_cli > 0 then
    evid := null;
    insert into public.eventos_dominio (tipo, chave, alvo_tipo, payload, processado_em)
    values ('design.cliente_parado', 'design.cliente_parado:' || hoje::text, 'sistema',
            jsonb_build_object('pecas', n_cli, 'dias', dias_cli), now())
    on conflict (chave) do nothing
    returning id into evid;
    if evid is not null then
      criados := criados + public.notif_entregar(evid, 'design.cliente_parado', 'Cliente sem resposta',
        n_cli || case when n_cli = 1 then ' peça aguardando' else ' peças aguardando' end ||
          ' o cliente há 3 dias ou mais' || coalesce(' · ' || public.notif_corta(nomes_cli, 90), '') || '.',
        '#/design?aba=aprovadas&limpar=1', null, null, null,
        array['coordenador'], 'co_aprovacoes', null);
    end if;
  end if;

  return criados;
end;
$function$;
