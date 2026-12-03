-- Asserções da zzz398 (filtro de agência nas views que rodam com direitos do dono)
\set ON_ERROR_STOP 1

-- IDs fixos. Agência própria deste teste (E8).
--   E8 = agência "P1 views"; AB = admin B7; AP = admin E8; UC = portal ligado a CB; CB = cliente B7; CP = cliente E8
insert into agencias (id, nome, modulos) values ('00000000-0000-0000-0000-0000000000e8', 'P1 views', array['clientes']);
insert into perfis (id, nome, username, papel) values
  ('00000000-0000-0000-0000-0000000398a1', 'Admin B7', 'vw_ab', 'admin'),
  ('00000000-0000-0000-0000-0000000398c1', 'Portal', 'vw_uc', 'cliente');
insert into perfis (id, nome, username, papel, agencia_id) values
  ('00000000-0000-0000-0000-0000000398a2', 'Admin P1', 'vw_ap', 'admin', '00000000-0000-0000-0000-0000000000e8');
insert into clientes (id, nome) values ('00000000-0000-0000-0000-000000398cb0', 'CB views');
insert into clientes (id, nome, agencia_id) values ('00000000-0000-0000-0000-000000398cf0', 'CP views', '00000000-0000-0000-0000-0000000000e8');
insert into perfil_clientes (client_id, perfil_id) values ('00000000-0000-0000-0000-000000398cb0', '00000000-0000-0000-0000-0000000398c1');

-- o que as views de dono devolvem:
--   conteudos_portal: conteúdos não apagados (equipe interna: todos; portal: visivel_cliente + posso_ver_cliente)
insert into conteudos (client_id, visivel_cliente) values
  ('00000000-0000-0000-0000-000000398cb0', true), ('00000000-0000-0000-0000-000000398cb0', false),
  ('00000000-0000-0000-0000-000000398cf0', true), ('00000000-0000-0000-0000-000000398cf0', false);
--   status_itens_portal: itens não apagados de status não apagado (portal: só publicado)
insert into status_semanais (id, client_id, semana_inicio, semana_fim, publicado_em) values
  ('00000000-0000-0000-0000-000000398eb0', '00000000-0000-0000-0000-000000398cb0', '2026-12-01', '2026-12-07', now()),
  ('00000000-0000-0000-0000-000000398eb1', '00000000-0000-0000-0000-000000398cb0', '2026-12-08', '2026-12-14', null),
  ('00000000-0000-0000-0000-000000398ef0', '00000000-0000-0000-0000-000000398cf0', '2026-12-01', '2026-12-07', now());
insert into status_itens (report_id, titulo) values
  ('00000000-0000-0000-0000-000000398eb0', 'b7 publicado'), ('00000000-0000-0000-0000-000000398eb1', 'b7 rascunho'),
  ('00000000-0000-0000-0000-000000398ef0', 'p1 a'), ('00000000-0000-0000-0000-000000398ef0', 'p1 b');
--   promo1010_*: agregados das tabelas de captação (sem cliente = da B7)
insert into promo1010_visits (stage, visitor_id, utm_source) values ('lp', 'v1', 'ig'), ('lp', 'v2', 'ig'), ('form', 'v1', '');
insert into promo1010_leads (stage, utm_source) values ('lp', 'ig'), ('form', '');
-- views de teste para os caminhos sem exemplo no banco real: cliente_id, sem coluna de cliente
create view public.zz_v_cliente_id as select id, cliente_id from public.ia_conversas;
create view public.zz_v_sem_cliente as select id, rotulo from public.modulos;
insert into ia_conversas (cliente_id, perfil_id) values
  ('00000000-0000-0000-0000-000000398cb0', '00000000-0000-0000-0000-0000000398a1'),
  ('00000000-0000-0000-0000-000000398cf0', '00000000-0000-0000-0000-0000000398a2'),
  (null, '00000000-0000-0000-0000-0000000398a1');

create or replace function pg_temp.sou(p uuid) returns void language sql as $$ select set_config('teste.uid', p::text, false) $$;
-- desembrulha uma view filtrada pela zzz398 (volta à definição original)
create or replace function pg_temp.desembrulhar(p text) returns void language plpgsql as $$
declare d text; o text[]; i int; j int; fim constant text := ') agencias_v';
begin
  select pg_get_viewdef(c.oid), c.reloptions into d, o from pg_class c where c.oid = ('public.' || quote_ident(p))::regclass;
  if position('/* agencias */' in d) = 0 then return; end if;
  i := position('FROM ( ' in d) + length('FROM ( ');
  j := length(d) - position(reverse(fim) in reverse(d)) - length(fim) + 2;
  execute format('create or replace view public.%I%s as %s', p,
                 case when o is null then '' else format(' with (%s)', array_to_string(o, ', ')) end, substr(d, i, j - i));
end $$;

-- estado do catálogo de cada view: colunas, reloptions, dono, grants, comentário, marcador
create or replace function pg_temp.catalogo() returns table (nome text, colunas text, opcoes text, dono text, acl text, comentario text, marcada boolean)
language sql as $$
  select c.relname::text,
         (select string_agg(format('%s:%s:%s', k.ordinal_position, k.column_name, k.udt_name), ',' order by k.ordinal_position)
            from information_schema.columns k where k.table_schema = 'public' and k.table_name = c.relname),
         c.reloptions::text, pg_get_userbyid(c.relowner)::text, c.relacl::text, obj_description(c.oid, 'pg_class'),
         position('/* agencias */' in pg_get_viewdef(c.oid)) > 0
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
$$;

-- 1) o que a zzz398 (já aplicada pelo .sh) deixou
create temp table cat_aplicada as select * from pg_temp.catalogo();
do $$
declare v text;
begin
  select string_agg(nome, ',' order by nome) into v from cat_aplicada where marcada;
  assert v = 'conteudos_portal,promo1010_acessos,promo1010_funnel,status_itens_portal',
    'views filtradas pela zzz398 (as de dono, menos minha_sessao): ' || coalesce(v, '(nenhuma)');
  assert (select count(*) from cat_aplicada) >= 26 + 2, 'todas as views do inventário carregaram';
  assert not (select marcada from cat_aplicada where nome = 'minha_sessao'), 'minha_sessao (só a própria linha) não é embrulhada';
  assert pg_get_viewdef('public.minha_sessao'::regclass) ~* 'where\s+\(?\s*id\s*=\s*auth\.uid\(\)\s*\)?\s*;?\s*$',
    'minha_sessao filtra por auth.uid()';
end $$;

-- 2) volta ao "antes": desembrulha, e deixa as views de dono como no ar (security_barrier, grants, comentário).
--    clientes_resumo vira de dono (é invoker no ar) para exercitar o caminho dela; as zz_v_* também são de dono.
select pg_temp.desembrulhar(nome) from cat_aplicada where marcada;
alter view public.conteudos_portal set (security_barrier = true);
alter view public.status_itens_portal set (security_barrier = true);
alter view public.clientes_resumo reset (security_invoker);
comment on view public.conteudos_portal is 'portal: conteúdos';
grant select on public.conteudos_portal, public.status_itens_portal, public.promo1010_acessos, public.promo1010_funnel,
  public.clientes_resumo, public.zz_v_cliente_id, public.zz_v_sem_cliente to anon;
grant select on public.zz_v_cliente_id, public.zz_v_sem_cliente to authenticated;
create temp table cat_antes as select * from pg_temp.catalogo();
do $$ begin
  assert not exists (select 1 from cat_antes where marcada), 'desembrulhou tudo';
  assert not exists (select 1 from cat_antes a join cat_aplicada d using (nome) where a.colunas is distinct from d.colunas),
    'colunas das views embrulhadas = originais';
end $$;

-- agência dona de uma linha de view (como superusuário): pelo cliente da linha ou pelo perfil; nula = sem dono
create or replace function pg_temp.agencia_cli(p text) returns uuid language sql as $$
  select agencia_id from public.clientes where id = nullif(p, '')::uuid
$$;
create or replace function pg_temp.dona(v text, j jsonb) returns uuid language sql as $$
  select case
    when j ? 'client_id' then pg_temp.agencia_cli(j->>'client_id')
    when j ? 'cliente_id' then pg_temp.agencia_cli(j->>'cliente_id')
    when j ? 'gravacao_client_id' then pg_temp.agencia_cli(j->>'gravacao_client_id')
    when v = 'clientes_resumo' then pg_temp.agencia_cli(j->>'id')
    when v = 'status_itens_portal' then pg_temp.agencia_cli((select client_id::text from public.status_semanais where id = (j->>'report_id')::uuid))
    when v = 'design_producao_linha' then pg_temp.agencia_cli((select client_id::text from public.linhas_editoriais where id = (j->>'linha_id')::uuid))
    when v = 'gravacao_itens_resumo' then pg_temp.agencia_cli((select client_id::text from public.gravacoes where id = (j->>'gravacao_id')::uuid))
    when v in ('video_comentarios_resumo', 'video_versoes_resumo')
      then pg_temp.agencia_cli((select client_id::text from public.demandas_edicao where id = (j->>'demanda_id')::uuid))
    when v in ('minha_sessao', 'videomakers_elegiveis') then (select agencia_id from public.perfis where id = (j->>'id')::uuid)
  end
$$;

-- {view: [total, linhas de agência ≠ B7, linhas fora da E8 (sem dono conta como fora), hash do conteúdo]}
create or replace function pg_temp.contar(p_uid uuid) returns jsonb language plpgsql as $$
declare r record; linhas jsonb; res jsonb := '{}';
begin
  perform set_config('teste.uid', coalesce(p_uid::text, ''), false);
  for r in select nome from pg_temp.catalogo() order by 1 loop
    if p_uid is null then set role anon; else set role authenticated; end if;
    if has_table_privilege(('public.' || quote_ident(r.nome))::regclass, 'select') then
      execute format('select coalesce(jsonb_agg(to_jsonb(v) order by to_jsonb(v)::text), ''[]'') from public.%I v', r.nome) into linhas;
      reset role;
      res := res || jsonb_build_object(r.nome, (
        select jsonb_build_array(count(*),
                 count(*) filter (where d is not null and d <> '00000000-0000-0000-0000-0000000000b7'),
                 count(*) filter (where d is distinct from '00000000-0000-0000-0000-0000000000e8'),
                 md5(linhas::text))
          from (select pg_temp.dona(r.nome, e) d from jsonb_array_elements(linhas) e) x));
    end if;
    reset role;
  end loop;
  return res;
end $$;

create temp table antes (quem text primary key, c jsonb);
insert into antes values
  ('ab', pg_temp.contar('00000000-0000-0000-0000-0000000398a1')),
  ('ap', pg_temp.contar('00000000-0000-0000-0000-0000000398a2')),
  ('uc', pg_temp.contar('00000000-0000-0000-0000-0000000398c1')),
  ('anon', pg_temp.contar(null));

-- 3) aplica a zzz398 de novo sobre as originais (e mais uma vez: idempotente)
\i supabase/sql/zzz398_agencias_views.sql
create temp table cat_1 as select * from pg_temp.catalogo();
\i supabase/sql/zzz398_agencias_views.sql
create temp table cat_depois as select * from pg_temp.catalogo();

-- estrutura: colunas, reloptions, dono, grants e comentário iguais; marcador onde deve; 2ª passada não muda nada
do $$
declare v text;
begin
  select string_agg(nome, ',' order by nome) into v from cat_depois where marcada;
  assert v = 'clientes_resumo,conteudos_portal,promo1010_acessos,promo1010_funnel,status_itens_portal,zz_v_cliente_id,zz_v_sem_cliente',
    'views de dono filtradas: ' || coalesce(v, '(nenhuma)');
  select string_agg(format('%s: antes %s / depois %s', a.nome, row(a.colunas, a.opcoes, a.dono, a.acl, a.comentario),
                           row(d.colunas, d.opcoes, d.dono, d.acl, d.comentario)), E'\n') into v
    from cat_antes a full join cat_depois d using (nome)
   where row(a.colunas, a.opcoes, a.dono, a.acl, a.comentario) is distinct from row(d.colunas, d.opcoes, d.dono, d.acl, d.comentario);
  assert v is null, E'catálogo das views mudou:\n' || v;
  assert (select opcoes from cat_depois where nome = 'conteudos_portal') = '{security_barrier=true}', 'security_barrier mantido';
  assert (select acl from cat_depois where nome = 'conteudos_portal') like '%anon=r/%', 'grant mantido';
  assert not exists (select 1 from cat_1 a join cat_depois d using (nome)
                      where a is distinct from d), '2ª aplicação não mudou nada';
  select string_agg(nome, ',') into v from cat_depois d
   where marcada and (select count(*) from regexp_matches(pg_get_viewdef(('public.' || quote_ident(nome))::regclass), 'agencias_v', 'g')) <> 1;
  assert v is null, 'embrulhada mais de uma vez: ' || v;
end $$;

create temp table depois (quem text primary key, c jsonb);
insert into depois values
  ('ab', pg_temp.contar('00000000-0000-0000-0000-0000000398a1')),
  ('ap', pg_temp.contar('00000000-0000-0000-0000-0000000398a2')),
  ('uc', pg_temp.contar('00000000-0000-0000-0000-0000000398c1')),
  ('anon', pg_temp.contar(null));

-- AP (admin da parceira): nenhuma linha fora da E8 em view nenhuma; e segue vendo as suas
do $$
declare d jsonb := (select c from depois where quem = 'ap'); a jsonb := (select c from antes where quem = 'ap'); k text;
begin
  assert (select count(*) from jsonb_object_keys(d)) >= 28, 'contou todas as views: ' || (select count(*) from jsonb_object_keys(d));
  for k in select jsonb_object_keys(d) loop
    assert (d->k->>2)::int = 0, format('AP vê linhas fora da P1 em %s: %s', k, d->k);
  end loop;
  foreach k in array array['conteudos_portal', 'status_itens_portal', 'promo1010_acessos', 'promo1010_funnel',
                           'clientes_resumo', 'zz_v_cliente_id', 'zz_v_sem_cliente'] loop
    assert (a->k->>2)::int > 0, format('antes AP via linhas alheias em %s (cenário válido): %s', k, a->k);
  end loop;
  assert (d->'conteudos_portal'->>0)::int = 2, 'AP vê os 2 conteúdos do CP: ' || (d->'conteudos_portal');
  assert (d->'status_itens_portal'->>0)::int = 2, 'AP vê os 2 itens do CP: ' || (d->'status_itens_portal');
  assert (d->'clientes_resumo'->>0)::int = 1, 'AP vê só o CP em clientes_resumo';
  assert (d->'zz_v_cliente_id'->>0)::int >= 1, 'AP vê a conversa do CP';
  assert (d->'minha_sessao'->>0)::int = 1, 'AP lê a própria sessão';
end $$;

-- AB (admin da B7): exatamente o que via antes, menos o que é de parceira
do $$
declare d jsonb := (select c from depois where quem = 'ab'); a jsonb := (select c from antes where quem = 'ab'); k text;
begin
  for k in select jsonb_object_keys(a) loop
    assert (d->k->>0)::int = (a->k->>0)::int - (a->k->>1)::int, format('AB em %s: antes %s, depois %s', k, a->k, d->k);
    assert (d->k->>1)::int = 0, format('AB vê linha de parceira em %s: %s', k, d->k);
  end loop;
  foreach k in array array['conteudos_portal', 'status_itens_portal', 'clientes_resumo', 'zz_v_cliente_id'] loop
    assert (a->k->>1)::int > 0, format('antes AB via linha de parceira em %s (cenário válido): %s', k, a->k);
  end loop;
  foreach k in array array['promo1010_acessos', 'promo1010_funnel', 'zz_v_sem_cliente'] loop
    assert (d->k->>0)::int > 0 and d->k = a->k, format('AB segue vendo %s inteira: antes %s, depois %s', k, a->k, d->k);
  end loop;
end $$;
-- AB segue vendo as linhas de cliente nulo
create temp table nulos as select count(*) n from public.zz_v_cliente_id where cliente_id is null;
grant select on nulos to authenticated;
set role authenticated;
select pg_temp.sou('00000000-0000-0000-0000-0000000398a1');
do $$ begin
  assert (select count(*) from public.zz_v_cliente_id where cliente_id is null) = (select n from nulos) and (select n from nulos) > 0,
    'AB segue vendo a conversa de cliente nulo';
end $$;
reset role;

-- UC (portal) e anon: views do portal idênticas (conteúdo, não só contagem); as demais também
do $$
declare d jsonb; a jsonb; k text; q text;
begin
  foreach q in array array['uc', 'anon'] loop
    d := (select c from depois where quem = q); a := (select c from antes where quem = q);
    for k in select jsonb_object_keys(a) loop
      assert d->k = a->k, format('%s em %s: antes %s, depois %s', q, k, a->k, d->k);
    end loop;
    assert (select count(*) from jsonb_object_keys(d)) = (select count(*) from jsonb_object_keys(a)), q || ': mesmas views legíveis';
  end loop;
  a := (select c from antes where quem = 'uc');
  foreach k in array array['conteudos_portal', 'status_itens_portal'] loop
    assert (a->k->>1)::int > 0 and (a->k->>0)::int > (a->k->>1)::int, format('portal via linhas de B7 e de parceira em %s: %s', k, a->k);
  end loop;
  assert (select c from antes where quem = 'anon') ? 'conteudos_portal', 'anon lê conteudos_portal (grant do teste)';
  assert ((select c from antes where quem = 'anon')->'promo1010_funnel'->>0)::int > 0, 'anon vê promo1010_funnel';
end $$;

-- limpeza: clientes_resumo volta a ser invoker e sem filtro; zz_v_* somem
select pg_temp.desembrulhar('clientes_resumo');
alter view public.clientes_resumo set (security_invoker = true);
revoke select on public.conteudos_portal, public.status_itens_portal, public.promo1010_acessos, public.promo1010_funnel,
  public.clientes_resumo from anon;
alter view public.conteudos_portal reset (security_barrier);
alter view public.status_itens_portal reset (security_barrier);
comment on view public.conteudos_portal is null;
drop view public.zz_v_cliente_id, public.zz_v_sem_cliente;
select set_config('teste.uid', '', false);
