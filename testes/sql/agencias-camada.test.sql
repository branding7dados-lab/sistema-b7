-- Asserções da zzz397 (camada restritiva agencia_camada em todas as tabelas de public)
\set ON_ERROR_STOP 1
create or replace function pg_temp.sou(p uuid) returns void language sql as $$ select set_config('teste.uid', p::text, false) $$;
create or replace function pg_temp.recusa(p_sql text, p_como text) returns void language plpgsql as $$
begin
  begin execute p_sql; exception when others then
    if p_como = '42501' and sqlstate <> '42501' then raise exception 'esperava 42501 em: % (veio %: %)', p_sql, sqlstate, sqlerrm; end if;
    if p_como <> '42501' and position(p_como in sqlerrm) = 0 then raise exception 'esperava "%" em: % (veio: %)', p_como, p_sql, sqlerrm; end if;
    return;
  end;
  raise exception 'deveria ter recusado: %', p_sql;
end $$;

-- IDs fixos. Agência própria deste teste (E7) para não depender dos dados da agencias-base.
--   E7 = agência "P1"; AB = admin B7; AP = admin P1; UC = portal ligado a CB; CB = cliente B7; CP = cliente P1
insert into agencias (id, nome, modulos) values ('00000000-0000-0000-0000-0000000000e7', 'P1 camada', array['clientes']);
insert into perfis (id, nome, username, papel) values
  ('00000000-0000-0000-0000-0000000397a1', 'Admin B7', 'cam_ab', 'admin'),
  ('00000000-0000-0000-0000-0000000397c1', 'Portal', 'cam_uc', 'cliente');
insert into perfis (id, nome, username, papel, agencia_id) values
  ('00000000-0000-0000-0000-0000000397a2', 'Admin P1', 'cam_ap', 'admin', '00000000-0000-0000-0000-0000000000e7');
-- AI = perfil INATIVO da P1 (continua da P1); NP = autenticado sem perfil ('...397f9')
insert into perfis (id, nome, username, papel, estado, agencia_id) values
  ('00000000-0000-0000-0000-0000000397a4', 'Inativo P1', 'cam_ai', 'admin', 'inativa', '00000000-0000-0000-0000-0000000000e7');
insert into clientes (id, nome) values ('00000000-0000-0000-0000-000000397cb0', 'CB');
insert into clientes (id, nome, agencia_id) values ('00000000-0000-0000-0000-000000397cf0', 'CP', '00000000-0000-0000-0000-0000000000e7');
insert into perfil_clientes (client_id, perfil_id) values ('00000000-0000-0000-0000-000000397cb0', '00000000-0000-0000-0000-0000000397c1');
insert into conteudos (client_id) values ('00000000-0000-0000-0000-000000397cb0'), ('00000000-0000-0000-0000-000000397cf0');
insert into roteiros (client_id) values ('00000000-0000-0000-0000-000000397cb0'), ('00000000-0000-0000-0000-000000397cf0'), (null);
insert into linhas_editoriais (client_id, ano, mes) values ('00000000-0000-0000-0000-000000397cb0', 2026, 12), ('00000000-0000-0000-0000-000000397cf0', 2026, 12);
-- tabela com cliente_id (e não client_id)
insert into ia_conversas (cliente_id, perfil_id) values
  ('00000000-0000-0000-0000-000000397cb0', '00000000-0000-0000-0000-0000000397a1'),
  ('00000000-0000-0000-0000-000000397cf0', '00000000-0000-0000-0000-0000000397a2'),
  (null, '00000000-0000-0000-0000-0000000397a1');
-- client_id ÓRFÃO (sem linha em clientes; trends não tem FK) e uma linha do CP
insert into trends (client_id, titulo) values ('00000000-0000-0000-0000-000000397dd0', 'orfa'), ('00000000-0000-0000-0000-000000397cf0', 'cp');
-- tabela sem coluna de cliente
insert into modulos (id, rotulo) values ('cam_teste', 'Camada');

-- Tabela sem RLS (produção hoje não tem nenhuma; o caminho é testado com esta): reaplica a zzz397
create table public.zz_camada_legado (id int, client_id uuid);
grant select, insert on public.zz_camada_legado to authenticated, anon;
insert into public.zz_camada_legado values (1, '00000000-0000-0000-0000-000000397cb0'), (2, '00000000-0000-0000-0000-000000397cf0');
\i supabase/sql/zzz397_agencias_camada.sql

-- Contagens por tabela vistas por um usuário:
--   {tabela: [total, linhas de agência ≠ B7, linhas fora da E7, o que um autenticado SEM perfil deve ver]}
--   (sem perfil: linhas de cliente nulo/órfão; nenhum cliente; perfis e tabelas sem cliente inteiras)
create or replace function pg_temp.contar(p_uid uuid) returns jsonb language plpgsql as $$
declare
  r record; col text; tot bigint; nb7 bigint; fora bigint; res jsonb := '{}';
  ext uuid[] := (select array_agg(id) from public.clientes where agencia_id <> '00000000-0000-0000-0000-0000000000b7');
  e7 uuid[] := (select array_agg(id) from public.clientes where agencia_id = '00000000-0000-0000-0000-0000000000e7');
  todos uuid[] := (select array_agg(id) from public.clientes); np bigint;
begin
  perform set_config('teste.uid', coalesce(p_uid::text, ''), false);
  if p_uid is null then set role anon; else set role authenticated; end if;
  for r in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relispartition
              and c.relname not in ('agencias', 'b7_migracoes')
              and has_table_privilege(c.oid, 'select') order by 1 loop
    select a.attname into col from pg_attribute a join pg_class c on c.oid = a.attrelid
     where c.relname = r.relname and c.relnamespace = 'public'::regnamespace and a.attnum > 0 and not a.attisdropped
       and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
     order by a.attname = 'client_id' desc limit 1;
    if r.relname in ('clientes', 'perfis') then
      execute format($q$select count(*), count(*) filter (where agencia_id <> '00000000-0000-0000-0000-0000000000b7'),
                               count(*) filter (where agencia_id <> '00000000-0000-0000-0000-0000000000e7') from public.%I$q$, r.relname)
        into tot, nb7, fora;
      np := case when r.relname = 'clientes' then 0 else tot end;
    elsif col is not null then
      execute format('select count(*), count(*) filter (where %1$I = any($1)), count(*) filter (where %1$I is null or %1$I <> all($2)),'
                     ' count(*) filter (where %1$I is null or %1$I <> all($3)) from public.%2$I', col, r.relname)
        into tot, nb7, fora, np using ext, e7, todos;
    else
      execute format('select count(*), 0, count(*), count(*) from public.%I', r.relname) into tot, nb7, fora, np;
    end if;
    res := res || jsonb_build_object(r.relname, jsonb_build_array(tot, nb7, fora, np));
    col := null;
  end loop;
  reset role;
  return res;
end $$;

-- "Antes": as mesmas contagens com a camada desligada (políticas removidas numa subtransação desfeita)
create temp table antes (quem text primary key, c jsonb);
do $$
declare r record; ab jsonb; ap jsonb; uc jsonb; an jsonb; np jsonb; ai jsonb;
begin
  begin
    for r in select tablename from pg_policies where schemaname = 'public' and policyname = 'agencia_camada' loop
      execute format('drop policy agencia_camada on public.%I', r.tablename);
    end loop;
    ab := pg_temp.contar('00000000-0000-0000-0000-0000000397a1');
    ap := pg_temp.contar('00000000-0000-0000-0000-0000000397a2');
    uc := pg_temp.contar('00000000-0000-0000-0000-0000000397c1');
    an := pg_temp.contar(null);
    np := pg_temp.contar('00000000-0000-0000-0000-0000000397f9');
    ai := pg_temp.contar('00000000-0000-0000-0000-0000000397a4');
    raise exception using errcode = 'TT397', message = 'desfaz';
  exception when sqlstate 'TT397' then null;
  end;
  insert into antes values ('ab', ab), ('ap', ap), ('uc', uc), ('anon', an), ('np', np), ('ai', ai);
end $$;

-- estrutura: a política existe em toda tabela de public, menos agencias e b7_migracoes
do $$
declare faltam text; sobram text;
begin
  select string_agg(c.relname, ', ') into faltam from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
     and c.relname not in ('agencias', 'b7_migracoes', 'agencias_funcoes_sem_guarda')
     and not exists (select 1 from pg_policy p where p.polrelid = c.oid and p.polname = 'agencia_camada' and not p.polpermissive and p.polcmd = '*');
  assert faltam is null, 'tabelas sem agencia_camada restritiva: ' || faltam;
  select string_agg(c.relname, ', ') into sobram from pg_class c join pg_policy p on p.polrelid = c.oid
   where c.relname in ('agencias', 'b7_migracoes', 'agencias_funcoes_sem_guarda') and p.polname = 'agencia_camada';
  assert sobram is null, 'agencia_camada não deveria estar em: ' || sobram;
  assert (select relrowsecurity from pg_class where oid = 'public.zz_camada_legado'::regclass), 'tabela sem RLS ganhou RLS';
  assert exists (select 1 from pg_policy where polrelid = 'public.zz_camada_legado'::regclass and polname = 'agencia_legado' and polpermissive),
    'tabela sem RLS ganhou a permissiva agencia_legado';
  assert (select count(*) from pg_policy where polname = 'agencia_legado') = 1, 'agencia_legado só onde não havia RLS';
end $$;

-- AP (admin da parceira): só as linhas do CP e, em perfis, só ele mesmo
do $$
declare d jsonb := pg_temp.contar('00000000-0000-0000-0000-0000000397a2'); a jsonb := (select c from antes where quem = 'ap'); k text;
begin
  assert (select count(*) from jsonb_object_keys(d)) >= 155, 'contou todas as tabelas: ' || (select count(*) from jsonb_object_keys(d));
  for k in select jsonb_object_keys(d) loop
    assert (d->k->>2)::int = 0, format('AP vê linhas fora da P1 em %s: %s', k, d->k);
  end loop;
  assert (a->'conteudos'->>2)::int > 0 and (a->'perfis'->>2)::int > 0, 'antes da camada AP via linhas alheias (cenário válido)';
  foreach k in array array['conteudos', 'roteiros', 'linhas_editoriais', 'ia_conversas', 'clientes', 'zz_camada_legado'] loop
    assert (d->k->>0)::int = 1, format('AP vê exatamente 1 linha (do CP) em %s: %s', k, d->k);
  end loop;
  assert (d->'perfis'->>0)::int = 2, 'AP vê só os perfis da P1 (ele e o inativo AI): ' || (d->'perfis');
  assert (d->'modulos'->>0)::int = 0, 'AP não vê tabela sem coluna de cliente';
  assert (d->'perfil_clientes'->>0)::int = 0, 'AP não vê vínculo de portal da B7';
  assert (d->'trends'->>0)::int = 1, 'AP vê só a trend do CP (não a órfã)';
end $$;

-- AI (perfil inativo da P1): continua parceira; nada fora da P1, nem nulos nem órfãos
do $$
declare d jsonb := pg_temp.contar('00000000-0000-0000-0000-0000000397a4'); a jsonb := (select c from antes where quem = 'ai'); k text;
begin
  for k in select jsonb_object_keys(d) loop
    assert (d->k->>2)::int = 0, format('inativo da P1 vê linhas fora da P1 em %s: %s', k, d->k);
  end loop;
  assert (a->'conteudos'->>2)::int > 0, 'antes da camada o inativo via conteúdos da B7 (cenário válido)';
  assert (d->'roteiros'->>0)::int = 1 and (d->'trends'->>0)::int = 1, 'inativo da P1: só as linhas do CP';
end $$;

-- NP (autenticado sem perfil): linhas de cliente nulo/órfão sim, de cliente existente não; resto como antes
do $$
declare d jsonb := pg_temp.contar('00000000-0000-0000-0000-0000000397f9'); a jsonb := (select c from antes where quem = 'np'); k text;
begin
  for k in select jsonb_object_keys(a) loop
    assert (d->k->>0)::int = (a->k->>3)::int, format('sem perfil em %s: antes %s, depois %s', k, a->k, d->k);
  end loop;
  assert (d->'roteiros'->>0)::int = 1, 'sem perfil vê o roteiro de cliente nulo';
  assert (d->'trends'->>0)::int = 1, 'sem perfil vê a trend órfã';
  assert (d->'conteudos'->>0)::int = 0, 'sem perfil não vê conteúdo de cliente existente';
end $$;

-- AB (admin da B7): exatamente o que via antes, menos o que é de parceira
do $$
declare d jsonb := pg_temp.contar('00000000-0000-0000-0000-0000000397a1'); a jsonb := (select c from antes where quem = 'ab'); k text;
begin
  for k in select jsonb_object_keys(a) loop
    assert (d->k->>0)::int = (a->k->>0)::int - (a->k->>1)::int, format('AB em %s: antes %s, depois %s', k, a->k, d->k);
    assert (d->k->>1)::int = 0, format('AB vê linha de parceira em %s: %s', k, d->k);
  end loop;
  foreach k in array array['conteudos', 'roteiros', 'linhas_editoriais', 'ia_conversas', 'clientes', 'perfis', 'zz_camada_legado'] loop
    assert (a->k->>1)::int > 0, format('antes AB via linha de parceira em %s (cenário válido)', k);
  end loop;
  assert (d->'roteiros'->>0)::int = (a->'roteiros'->>0)::int - 1, 'AB segue vendo o roteiro de client_id nulo';
  assert (d->'trends'->>0)::int = (a->'trends'->>0)::int - 1 and (d->'trends'->>0)::int >= 1, 'AB segue vendo a trend órfã';
  assert (d->'modulos'->>0)::int = (a->'modulos'->>0)::int and (d->'modulos'->>0)::int > 0, 'AB segue vendo tabela sem cliente';
end $$;

-- UC (portal) e anon: o mesmo que antes. Exceção do portal: perfis de parceira (a regra de perfis vale p/ todo perfil;
-- no banco real o portal não lê perfis — perfis_leitura exige sou_equipe/sou_equipe_interna).
do $$
declare d jsonb := pg_temp.contar('00000000-0000-0000-0000-0000000397c1'); a jsonb := (select c from antes where quem = 'uc'); k text;
begin
  for k in select jsonb_object_keys(a) loop
    if k = 'perfis' then
      assert (d->k->>0)::int = (a->k->>0)::int - (a->k->>1)::int, format('UC em perfis: antes %s, depois %s', a->k, d->k);
    else
      assert d->k = a->k, format('UC em %s: antes %s, depois %s', k, a->k, d->k);
    end if;
  end loop;
  assert (d->'conteudos'->>0)::int >= 2, 'portal: camada não filtra conteúdos';
end $$;
do $$
declare d jsonb := pg_temp.contar(null); a jsonb := (select c from antes where quem = 'anon');
begin
  assert d = a, format('anon: antes %s, depois %s', a, d);
  assert (d->'zz_camada_legado'->>0)::int = 2, 'anon segue vendo a tabela legado inteira';
end $$;

-- clientes, ator por ator (mesmo resultado de cliente_da_minha_agencia(id))
create or replace function pg_temp.ve_clientes() returns text language sql as $$
  select coalesce(string_agg(nome, ',' order by nome), '') from public.clientes where nome in ('CB', 'CP')
$$;
set role authenticated;
select pg_temp.sou('00000000-0000-0000-0000-0000000397a1');
do $$ begin assert pg_temp.ve_clientes() = 'CB', 'AB em clientes: ' || pg_temp.ve_clientes(); end $$;
select pg_temp.sou('00000000-0000-0000-0000-0000000397a2');
do $$ begin assert pg_temp.ve_clientes() = 'CP', 'AP em clientes: ' || pg_temp.ve_clientes(); end $$;
select pg_temp.sou('00000000-0000-0000-0000-0000000397c1');
do $$ begin assert pg_temp.ve_clientes() = 'CB,CP', 'portal em clientes: ' || pg_temp.ve_clientes(); end $$;
select pg_temp.sou('00000000-0000-0000-0000-0000000397f9');  -- autenticado sem perfil: nenhum cliente (exists com agência nula)
do $$ begin assert pg_temp.ve_clientes() = '', 'sem perfil em clientes: ' || pg_temp.ve_clientes(); end $$;
reset role;
do $$
declare v text;
begin
  begin
    -- o esboço não dá select ao anon nem permissiva para ele; só para conferir que a camada não o filtra
    grant select on public.clientes to anon;
    create policy teste_anon on public.clientes for select to anon using (true);
    perform set_config('teste.uid', '', false);
    set role anon;
    v := pg_temp.ve_clientes();
    reset role;
    raise exception using errcode = 'TT397', message = 'desfaz';
  exception when sqlstate 'TT397' then null;
  end;
  assert v = 'CB,CP', 'anon em clientes: ' || v;
end $$;

-- /rpc/clientes_da_minha_agencia: portal e anon recebem nada; parceira só os seus; B7 os da B7.
-- cliente_da_minha_agencia(órfão): verdadeiro para B7, falso para P1.
set role authenticated;
select pg_temp.sou('00000000-0000-0000-0000-0000000397c1');
do $$ begin assert (select count(*) from clientes_da_minha_agencia()) = 0, 'portal: rpc vazio'; end $$;
select pg_temp.sou('00000000-0000-0000-0000-0000000397a2');
do $$ begin
  assert array(select clientes_da_minha_agencia()) = array['00000000-0000-0000-0000-000000397cf0'::uuid], 'P1: só o CP';
  assert not cliente_da_minha_agencia('00000000-0000-0000-0000-000000397dd0'), 'P1: órfão = falso';
  assert not cliente_orfao('00000000-0000-0000-0000-000000397dd0'), 'P1: cliente_orfao sempre falso';
end $$;
select pg_temp.sou('00000000-0000-0000-0000-0000000397a1');
reset role;
create temp table b7_ids as select id from clientes where agencia_id = '00000000-0000-0000-0000-0000000000b7';
grant select on b7_ids to authenticated;
set role authenticated;
do $$ begin
  assert (select array_agg(x order by x) from clientes_da_minha_agencia() x) = (select array_agg(id order by id) from b7_ids), 'B7: os clientes da B7';
  assert cliente_da_minha_agencia('00000000-0000-0000-0000-000000397dd0'), 'B7: órfão = verdadeiro';
  assert cliente_orfao('00000000-0000-0000-0000-000000397dd0') and not cliente_orfao('00000000-0000-0000-0000-000000397cf0'), 'B7: órfão sim, CP não';
end $$;
select set_config('teste.uid', '', false);
set role anon;
do $$ begin assert (select count(*) from clientes_da_minha_agencia()) = 0, 'anon: rpc vazio'; end $$;
reset role;

-- escrita
set role authenticated;
select pg_temp.sou('00000000-0000-0000-0000-0000000397a2');
select pg_temp.recusa($$insert into conteudos (client_id) values ('00000000-0000-0000-0000-000000397cb0')$$, '42501');
select pg_temp.recusa($$insert into roteiros (client_id) values (null)$$, '42501');
select pg_temp.recusa($$insert into trends (client_id) values ('00000000-0000-0000-0000-000000397dd1')$$, '42501');
select pg_temp.recusa($$insert into ia_conversas (cliente_id, perfil_id) values ('00000000-0000-0000-0000-000000397cb0', '00000000-0000-0000-0000-0000000397a2')$$, '42501');
select pg_temp.recusa($$insert into modulos (id, rotulo) values ('cam_ap', 'x')$$, '42501');
select pg_temp.recusa($$insert into clientes (nome) values ('Cliente na B7 pelo P1')$$, '42501');
insert into clientes (nome, agencia_id) values ('Cliente novo da P1', '00000000-0000-0000-0000-0000000000e7');
insert into conteudos (client_id) values ('00000000-0000-0000-0000-000000397cf0');
do $$ begin
  update conteudos set headline = 'x' where client_id = '00000000-0000-0000-0000-000000397cb0';
  assert not found, 'AP não altera conteúdo da B7';
end $$;
select pg_temp.recusa($$update conteudos set client_id = '00000000-0000-0000-0000-000000397cb0' where client_id = '00000000-0000-0000-0000-000000397cf0'$$, '42501');
select pg_temp.sou('00000000-0000-0000-0000-0000000397a1');
select pg_temp.recusa($$insert into conteudos (client_id) values ('00000000-0000-0000-0000-000000397cf0')$$, '42501');
insert into conteudos (client_id) values ('00000000-0000-0000-0000-000000397cb0');
insert into roteiros (client_id) values (null);
insert into clientes (nome) values ('Cliente novo da B7');
insert into trends (client_id, titulo) values ('00000000-0000-0000-0000-000000397dd1', 'orfa2');
do $$ begin
  update trends set nota = 'editada' where client_id = '00000000-0000-0000-0000-000000397dd0';
  assert found, 'AB altera a trend órfã';
end $$;
do $$ begin
  delete from conteudos where client_id = '00000000-0000-0000-0000-000000397cf0';
  assert not found, 'AB não apaga conteúdo da P1';
end $$;
reset role;
do $$ begin
  assert (select count(*) from conteudos where client_id = '00000000-0000-0000-0000-000000397cf0') = 2, 'conteúdos do CP intactos';
  assert exists (select 1 from clientes where nome = 'Cliente novo da B7' and agencia_id = '00000000-0000-0000-0000-0000000000b7'), 'B7 cria cliente';
  assert exists (select 1 from clientes where nome = 'Cliente novo da P1' and agencia_id = '00000000-0000-0000-0000-0000000000e7'), 'P1 cria cliente da própria agência';
end $$;

-- Review Focus 5: custo da camada em count(*) com 5.000 linhas do CB, como AB: ≤ 1,5× o tempo de HOJE.
-- "Hoje" = as políticas de leitura reais e versionadas de conteudos (não os using (true) do esboço):
--   conteudos_interna_leitura  using (sou_equipe_interna())  — migration_rls_corte_3.sql
--   conteudos_design_leitura   using (sou_designer())        — migration_design.sql (+ sou_designer real)
--   conteudos_cliente_leitura  using (false)                 — migration_portal_sem_observacoes.sql
-- Tudo numa subtransação desfeita, com índice de PK em perfis/clientes como no banco real.
insert into conteudos (client_id) select '00000000-0000-0000-0000-000000397cb0' from generate_series(1, 5000);
create or replace function pg_temp.cronometrar(p_reps int) returns float8 language plpgsql as $$
declare t0 timestamptz; n bigint;
begin
  set role authenticated;
  t0 := clock_timestamp();
  for i in 1..p_reps loop execute 'select count(*) from public.conteudos' into n; end loop;
  reset role;
  return extract(epoch from clock_timestamp() - t0);
end $$;
do $$
declare com float8 := 1e9; sem float8 := 1e9; t float8; n_com bigint; reps int := 5;
begin
  perform pg_temp.sou('00000000-0000-0000-0000-0000000397a1');
  begin
    create or replace function public.sou_designer()
    returns boolean language sql stable security definer set search_path = public as $f$
      select coalesce(public.meu_papel() = 'designer', false)
    $f$;
    alter policy conteudos_interna_leitura on public.conteudos using (public.sou_equipe_interna());
    alter policy conteudos_design_leitura on public.conteudos using (public.sou_designer());
    alter policy conteudos_cliente_leitura on public.conteudos using (false);
    create unique index on public.perfis (id);
    create unique index on public.clientes (id);
    analyze public.conteudos; analyze public.clientes; analyze public.perfis;
    perform pg_temp.cronometrar(2);  -- aquece
    for rodada in 1..7 loop
      com := least(com, pg_temp.cronometrar(reps));
      begin
        alter policy agencia_camada on public.conteudos using (true) with check (true);
        t := pg_temp.cronometrar(reps);
        raise exception using errcode = 'TT397', message = 'desfaz';
      exception when sqlstate 'TT397' then sem := least(sem, t);
      end;
    end loop;
    set role authenticated;
    select count(*) into n_com from public.conteudos;
    reset role;
    raise exception using errcode = 'TT398', message = 'desfaz';
  exception when sqlstate 'TT398' then null;
  end;
  raise warning 'camada: count(*) de conteudos (5.000+ linhas) como AB — hoje % ms, com camada % ms, razão %, custo absoluto % ms',
    round((sem * 1000 / reps)::numeric, 3), round((com * 1000 / reps)::numeric, 3), round((com / sem)::numeric, 2),
    round(((com - sem) * 1000 / reps)::numeric, 3);
  assert n_com >= 5000, 'AB vê as 5.000 linhas';
  assert com <= 1.5 * sem, format('camada custa mais de 1,5×: com %s s, sem %s s', com, sem);
end $$;
-- referência (só no log): custo absoluto contra o esboço sem filtro nenhum (permissivas using (true))
do $$
declare com float8 := 1e9; sem float8 := 1e9; t float8;
begin
  perform pg_temp.sou('00000000-0000-0000-0000-0000000397a1');
  for rodada in 1..5 loop
    com := least(com, pg_temp.cronometrar(20));
    begin
      alter policy agencia_camada on public.conteudos using (true) with check (true);
      t := pg_temp.cronometrar(20);
      raise exception using errcode = 'TT397', message = 'desfaz';
    exception when sqlstate 'TT397' then sem := least(sem, t);
    end;
  end loop;
  raise warning 'camada (referência, esboço sem filtro): sem % ms, com % ms, custo absoluto % ms por consulta',
    round((sem * 1000 / 20)::numeric, 3), round((com * 1000 / 20)::numeric, 3), round(((com - sem) * 1000 / 20)::numeric, 3);
end $$;

-- limpeza do que pode atrapalhar outros testes
drop table public.zz_camada_legado;
select set_config('teste.uid', '', false);
