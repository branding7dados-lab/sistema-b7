-- Asserções da zzz400 (camada restritiva agencia_camada em storage.objects)
-- As permissivas do esboço (using (true), to public) fazem o papel das 19 políticas reais.
\set ON_ERROR_STOP 1
create or replace function pg_temp.sou(p uuid) returns void language sql as $$ select set_config('teste.uid', coalesce(p::text, ''), false) $$;
create or replace function pg_temp.recusa(p_sql text) returns void language plpgsql as $$
begin
  begin execute p_sql; exception when others then
    if sqlstate <> '42501' then raise exception 'esperava 42501 em: % (veio %: %)', p_sql, sqlstate, sqlerrm; end if;
    return;
  end;
  raise exception 'deveria ter recusado: %', p_sql;
end $$;
create or replace function pg_temp.conta() returns bigint language sql as $$
  select count(*) from storage.objects where bucket_id = 'logos_teste400' $$;

-- AB = admin B7; AP = admin de parceira; UC = portal (papel cliente)
insert into agencias (id, nome, modulos) values ('00000000-0000-0000-0000-0000000400e0', 'P1 storage', array['clientes']);
insert into perfis (id, nome, username, papel) values
  ('00000000-0000-0000-0000-0000000400a1', 'Admin B7', 'sto_ab', 'admin'),
  ('00000000-0000-0000-0000-0000000400c1', 'Portal', 'sto_uc', 'cliente');
insert into perfis (id, nome, username, papel, agencia_id) values
  ('00000000-0000-0000-0000-0000000400a2', 'Admin P1', 'sto_ap', 'admin', '00000000-0000-0000-0000-0000000400e0');
insert into storage.objects (bucket_id, name) values ('logos_teste400', 'b7.png');
grant select on storage.objects to anon;

-- Antes da zzz400 (o harness já a aplicou: tira a política para voltar ao estado anterior): a parceira enxerga (é o que se quer fechar); portal e anon veem 1
drop policy if exists agencia_camada on storage.objects;
select pg_temp.sou('00000000-0000-0000-0000-0000000400a2');
set role authenticated;
do $$ begin if pg_temp.conta() <> 1 then raise exception 'pré: AP deveria ver 1 antes da zzz400'; end if; end $$;
reset role;

\i supabase/sql/zzz400_agencias_storage.sql

-- Política: restritiva, nome agencia_camada, só authenticated
do $$
declare p record;
begin
  select * into p from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'agencia_camada';
  if not found then raise exception 'agencia_camada ausente em storage.objects'; end if;
  if p.permissive <> 'RESTRICTIVE' then raise exception 'deveria ser restritiva: %', p.permissive; end if;
  if p.roles <> array['authenticated']::name[] then raise exception 'deveria ser só authenticated: %', p.roles; end if;
  if p.cmd <> 'ALL' then raise exception 'cmd %', p.cmd; end if;
  -- (select not sou_parceira()): vira initplan, uma chamada por consulta e não por linha
  if p.qual !~* '^\(?\s*SELECT\s+\(?NOT\s+(public\.)?sou_parceira\(\)' or p.with_check !~* '^\(?\s*SELECT\s+\(?NOT\s+(public\.)?sou_parceira\(\)' then
    raise exception 'using/with check deveriam ser (select not sou_parceira())';
  end if;
  if (select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'agencia_camada') <> 1 then
    raise exception 'duplicada';
  end if;
end $$;

-- AP: vê 0 e não insere
select pg_temp.sou('00000000-0000-0000-0000-0000000400a2');
set role authenticated;
do $$ begin if pg_temp.conta() <> 0 then raise exception 'AP deveria ver 0, viu %', pg_temp.conta(); end if; end $$;
select pg_temp.recusa($$insert into storage.objects (bucket_id, name) values ('logos_teste400', 'ap.png')$$);
reset role;

-- AB: vê 1 e insere
select pg_temp.sou('00000000-0000-0000-0000-0000000400a1');
set role authenticated;
do $$ begin if pg_temp.conta() <> 1 then raise exception 'AB deveria ver 1, viu %', pg_temp.conta(); end if; end $$;
insert into storage.objects (bucket_id, name) values ('logos_teste400', 'ab.png');
do $$ begin if pg_temp.conta() <> 2 then raise exception 'AB deveria ver 2 após inserir'; end if; end $$;
reset role;

-- Portal (papel cliente): igual a antes
select pg_temp.sou('00000000-0000-0000-0000-0000000400c1');
set role authenticated;
do $$ begin if pg_temp.conta() <> 2 then raise exception 'portal deveria ver 2, viu %', pg_temp.conta(); end if; end $$;
reset role;

-- Sem sessão (auth.uid() nulo) autenticado: não é parceira, vê como antes
select pg_temp.sou(null);
set role authenticated;
do $$ begin if pg_temp.conta() <> 2 then raise exception 'sem perfil deveria ver 2'; end if; end $$;
reset role;

-- anon: intocado por desenho (a camada é to authenticated)
set role anon;
do $$ begin if pg_temp.conta() <> 2 then raise exception 'anon deveria ver 2, viu %', pg_temp.conta(); end if; end $$;
reset role;

delete from storage.objects where bucket_id = 'logos_teste400';
select 'ok: agencias-storage' as resultado;
