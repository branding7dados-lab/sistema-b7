-- Asserções da zzz399 (guarda exige_nao_parceira nas RPCs security definer)
\set ON_ERROR_STOP 1

-- IDs fixos. Agência própria deste teste (E9).
--   E9 = agência "P1 rpcs"; AB = admin B7; AP = admin E9; UC = portal ligado a CB; CB = cliente B7
insert into agencias (id, nome, modulos) values ('00000000-0000-0000-0000-0000000000e9', 'P1 rpcs', array['clientes']);
insert into perfis (id, nome, username, papel) values
  ('00000000-0000-0000-0000-0000000399a1', 'Admin B7', 'rpc_ab', 'admin'),
  ('00000000-0000-0000-0000-0000000399c1', 'Portal', 'rpc_uc', 'cliente');
insert into perfis (id, nome, username, papel, agencia_id) values
  ('00000000-0000-0000-0000-0000000399a2', 'Admin P1', 'rpc_ap', 'admin', '00000000-0000-0000-0000-0000000000e9');
insert into clientes (id, nome) values ('00000000-0000-0000-0000-000000399cb0', 'CB rpcs');
insert into perfil_clientes (client_id, perfil_id) values ('00000000-0000-0000-0000-000000399cb0', '00000000-0000-0000-0000-0000000399c1');
insert into conteudos (client_id) values ('00000000-0000-0000-0000-000000399cb0'), ('00000000-0000-0000-0000-000000399cb0');

-- chama p_sql como p_uid (nulo = anon); devolve o resultado em texto ou 'ERRO:<sqlstate>'
create or replace function pg_temp.chamar(p_uid uuid, p_sql text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('teste.uid', coalesce(p_uid::text, ''), false);
  begin
    if p_uid is null then set role anon; else set role authenticated; end if;
    if p_sql ~* '^call ' then execute p_sql; else execute p_sql into r; end if;
    reset role;
  exception when others then
    reset role;
    return 'ERRO:' || sqlstate;
  end;
  return coalesce(r, '(nulo)');
end $$;
-- definição sem a guarda (as regex de reversão documentadas no topo da zzz399)
create or replace function pg_temp.sem_guarda(d text) returns text language sql as $$
  select regexp_replace(regexp_replace(regexp_replace(d,
    E'declare _guarda_parceira boolean := public\\.exige_nao_parceira\\(\\) is null; /\\* agencias \\*/\n', ''),
    E'select public\\.exige_nao_parceira\\(\\); /\\* agencias \\*/\n', ''),
    E'\n SELECT (public\\.)?exige_nao_parceira\\(\\) AS "/\\* agencias \\*/";', '')
$$;
-- forma RETURN que virou BEGIN ATOMIC: volta a RETURN (equivalente; ver o topo da zzz399)
create or replace function pg_temp.sem_guarda_retorno(d text) returns text language sql as $$
  select regexp_replace(pg_temp.sem_guarda(d), E'\nBEGIN ATOMIC\n RETURN ([^\n]*);\nEND\n$', E'\nRETURN \\1\n')
$$;
create or replace function pg_temp.marcada(p regprocedure) returns boolean language sql as $$
  select position('/* agencias */' in pg_get_functiondef(p)) > 0
$$;

-- 0) o que a zzz399 (já aplicada pelo .sh) deixou: os ajudantes de agência/papel nunca têm a guarda
do $$
declare v text;
begin
  select string_agg(p.oid::regprocedure::text, ', ') into v from pg_proc p
   where p.pronamespace = 'public'::regnamespace and pg_temp.marcada(p.oid)
     and (p.proname in ('minha_agencia', 'sou_parceira', 'agencia_tem_modulo', 'cliente_da_minha_agencia', 'exige_nao_parceira',
                        'meu_papel', 'posso_ver_cliente', 'agencia_livre', 'clientes_da_minha_agencia', 'cliente_orfao')
          or p.proname like 'sou\_%');
  assert v is null, 'ajudantes com guarda: ' || v;
end $$;

-- 1) funções de amostra (todas security definer, donas: postgres, salvo dito)
create table public.zz_rpc_log (n int not null);
insert into public.zz_rpc_log values (0);
create role zz_rpc_dono nologin bypassrls;
create role zz_rpc_extra nologin;
grant usage on schema public to zz_rpc_dono;
grant select on public.conteudos to zz_rpc_dono;

-- [1] plpgsql que devolve setof conteudos (com SET, strict, rows, cost, stable; dona zz_rpc_dono, grant extra)
create function public.zz_rpc_conteudos(p uuid) returns setof public.conteudos
language plpgsql stable strict security definer set search_path = public cost 33 rows 7 as $$
begin
  return query select * from public.conteudos where client_id = p order by id;
end
$$;
alter function public.zz_rpc_conteudos(uuid) owner to zz_rpc_dono;
-- [2] sql que devolve json (immutable, parallel safe, cost)
create function public.zz_rpc_json(p int) returns json
language sql immutable parallel safe security definer cost 5 as $$
  select json_build_object('dobro', p * 2)
$$;
-- [3] plpgsql returns void com declare
create function public.zz_rpc_void(p int) returns void
language plpgsql security definer set search_path = public as $$
declare
  v int := p;
begin
  update public.zz_rpc_log set n = n + v;
end
$$;
-- [4] usada em política (e ainda chama outra definer — tudo fica de fora: fecho)
create function public.zz_pol_folha() returns boolean language sql stable security definer as $$ select true $$;
create function public.zz_pol_meio() returns boolean language plpgsql stable security definer as $$
begin
  return public.zz_pol_folha();
end $$;
create function public.zz_pol_raiz() returns boolean language plpgsql stable security definer as $$
begin
  if not public.zz_pol_meio() then return false; end if;
  return not public.sou_parceira();
end $$;
create function public.zz_rpc_politica() returns boolean language sql stable security definer as $$ select true $$;
create function public.zz_pol_storage() returns boolean language sql stable security definer as $$ select true $$;
create table public.zz_rpc_tab (id int);
insert into public.zz_rpc_tab values (1), (2);
alter table public.zz_rpc_tab enable row level security;
create policy zz_rpc_tab_ler on public.zz_rpc_tab for select to authenticated using (public.zz_pol_raiz());
create policy zz_rpc_tab_por on public.zz_rpc_tab for insert to authenticated with check (zz_rpc_politica());
create policy zz_rpc_storage on storage.objects for select to authenticated using ("zz_pol_storage"());
grant select, insert on public.zz_rpc_tab to authenticated;
-- [5] returns trigger
create function public.zz_rpc_gatilho() returns trigger language plpgsql security definer as $$
begin
  return new;
end $$;
-- [6] sem grant para authenticated
create function public.zz_rpc_sem_grant() returns int language sql security definer as $$ select 6 $$;
revoke all on function public.zz_rpc_sem_grant() from public;

-- formas: <<rótulo>>, declare com "begin" em string/comentário/dollar/E'', blocos aninhados
create function public.zz_rpc_rotulo(p text) returns text
language plpgsql stable security definer set search_path = public as $$
<<principal>>
declare
  a text := 'begin';  -- begin aqui não conta
  b text := $q$ begin end $q$;
  /* begin /* aninhado begin */ begin */
  c text := E'it\'s begin';
  d text := 'x''begin''y';
  "e" text := 'end';
begin
  <<interno>>
  declare f text := 'BEGIN';
  begin
    a := a || f;
  end interno;
  begin
    if p is null then return null; end if;
  end;
  return a || '|' || b || '|' || c || '|' || d || '|' || e || '|' || p;
end principal;
$$;
-- maiúsculas, diretiva #variable_conflict e tudo numa linha
create function public.zz_rpc_maiusc() returns int language plpgsql security definer as $$#variable_conflict use_column
DECLARE x int := 41; BEGIN RETURN x + 1; END;$$;
-- exceção no bloco de topo: a guarda (inicializador de DECLARE) roda antes do tratador, que não a engole
create function public.zz_rpc_excecao() returns text language plpgsql security definer as $$
begin
  return 'corpo';
exception when others then
  return 'pegou';
end $$;
-- rótulo sem declare
create function public.zz_rpc_so_rotulo() returns text language plpgsql security definer as $$<<so>> begin return 'r'; end so$$;
-- já quebradas no ar (criadas sem checar o corpo): a zzz399 pula, não aborta
set check_function_bodies = off;
create function public.zz_rpc_quebrada_pl() returns int language plpgsql security definer as $$
declare v public.zz_rpc_log.nao_existe%type;
begin
  return 1;
end $$;
create function public.zz_rpc_quebrada_sql() returns int language sql security definer as $$ select nao_existe from public.zz_rpc_log $$;
reset check_function_bodies;
-- sql com comentário e search_path vazio; overloads (dois liberados, um sem grant)
create function public.zz_rpc_sobre(p int) returns int language sql stable security definer set search_path = '' as $$
  -- comentário: select 0
  select p + 1
$$;
create function public.zz_rpc_sobre(p text) returns text language sql stable security definer as $$ select p || '!' $$;
create function public.zz_rpc_sobre(p boolean) returns boolean language sql stable security definer as $$ select not p $$;
revoke all on function public.zz_rpc_sobre(boolean) from public;
-- sql com corpo padrão SQL: BEGIN ATOMIC e RETURN
create function public.zz_rpc_atom(p int) returns int language sql stable security definer
begin atomic
  select p + 10;
end;
create function public.zz_rpc_retorno(p int) returns int language sql immutable strict security definer
return p + 100;
-- procedure
create procedure public.zz_rpc_proc(p int) language plpgsql security definer as $$
begin
  update public.zz_rpc_log set n = n + p;
end $$;

-- (o resto fica com o EXECUTE padrão de PUBLIC, como no banco real: authenticated e anon executam)
grant execute on function public.zz_rpc_conteudos(uuid) to zz_rpc_extra;
-- minha_sessao usa minhas_empresas(): vira definer só neste teste (fica de fora: a sessão é lida no login)
alter function public.minhas_empresas() security definer;

create temp table amostra (f regprocedure primary key, chamada text);
insert into amostra values
  ('public.zz_rpc_conteudos(uuid)', 'select count(*) from public.zz_rpc_conteudos(''00000000-0000-0000-0000-000000399cb0'')'),
  ('public.zz_rpc_json(int)', 'select public.zz_rpc_json(21)::text'),
  ('public.zz_rpc_void(int)', 'select public.zz_rpc_void(1)::text'),
  ('public.zz_rpc_rotulo(text)', 'select public.zz_rpc_rotulo(''z'')'),
  ('public.zz_rpc_maiusc()', 'select public.zz_rpc_maiusc()'),
  ('public.zz_rpc_excecao()', 'select public.zz_rpc_excecao()'),
  ('public.zz_rpc_so_rotulo()', 'select public.zz_rpc_so_rotulo()'),
  ('public.zz_rpc_sobre(int)', 'select public.zz_rpc_sobre(1)'),
  ('public.zz_rpc_sobre(text)', 'select public.zz_rpc_sobre(''o'')'),
  ('public.zz_rpc_atom(int)', 'select public.zz_rpc_atom(1)'),
  ('public.zz_rpc_retorno(int)', 'select public.zz_rpc_retorno(1)'),
  ('public.zz_rpc_proc(int)', 'call public.zz_rpc_proc(1000)');
create temp table intocadas (f regprocedure primary key);
insert into intocadas values ('public.zz_pol_folha()'), ('public.zz_pol_meio()'), ('public.zz_pol_raiz()'),
  ('public.zz_rpc_politica()'), ('public.zz_pol_storage()'), ('public.zz_rpc_gatilho()'), ('public.zz_rpc_sem_grant()'),
  ('public.zz_rpc_sobre(boolean)'), ('public.minhas_empresas()'), ('public.zz_rpc_quebrada_pl()'), ('public.zz_rpc_quebrada_sql()');

create temp table antes as
select p.oid::regprocedure as f, pg_get_functiondef(p.oid) as def, p.proowner, p.proacl::text as acl
  from pg_proc p where p.oid in (select f from amostra union all select f from intocadas);
create temp table res_antes as
select a.f, u.quem,
       pg_temp.chamar(u.uid, a.chamada) as r
  from amostra a,
       (values ('AB', '00000000-0000-0000-0000-0000000399a1'::uuid), ('UC', '00000000-0000-0000-0000-0000000399c1'::uuid),
               ('anon', null::uuid), ('AP', '00000000-0000-0000-0000-0000000399a2'::uuid)) u(quem, uid);
do $$
begin
  assert (select count(*) from res_antes where r like 'ERRO:%') = 0, 'antes da zzz399 todas as chamadas funcionam: '
    || (select string_agg(f || ' ' || quem || ' ' || r, '; ') from res_antes where r like 'ERRO:%');
  assert (select n from zz_rpc_log) = 4 + 4000, 'void e procedure rodaram 4× cada: ' || (select n from zz_rpc_log);
  assert pg_temp.chamar('00000000-0000-0000-0000-0000000399a2', 'select count(*) from public.zz_rpc_tab') = '0', 'AP: 0 linhas';
  assert pg_temp.chamar('00000000-0000-0000-0000-0000000399a1', 'select count(*) from public.zz_rpc_tab') = '2', 'AB: 2 linhas';
end $$;
update zz_rpc_log set n = 0;

-- 1b) erro que NÃO é de compilação ao reexecutar a definição (aqui 55P03, lock, simulado por um gatilho de evento):
--     a zzz399 não pula a função — sobe o erro (nome(args) + SQLSTATE) e a migração inteira volta (nenhuma guarda)
create function public.zz_rpc_transitoria() returns int language sql security definer as $$ select 1 $$;
create function public.zz_rpc_evt() returns event_trigger language plpgsql as $$
begin
  if exists (select 1 from pg_event_trigger_ddl_commands() c
              where c.classid = 'pg_proc'::regclass and c.objid = to_regprocedure('public.zz_rpc_transitoria()')) then
    raise exception 'bloqueio simulado' using errcode = '55P03';
  end if;
end $$;
create event trigger zz_rpc_evt on ddl_command_end when tag in ('CREATE FUNCTION') execute function public.zz_rpc_evt();
\echo '(erro esperado a seguir: zzz399 ... zz_rpc_transitoria() ... SQLSTATE 55P03)'
\set ON_ERROR_STOP 0
\i supabase/sql/zzz399_agencias_rpcs.sql
\set ON_ERROR_STOP 1
select set_config('teste399.erro', :'LAST_ERROR_MESSAGE', false) is null;
drop event trigger zz_rpc_evt;
drop function public.zz_rpc_evt();
do $$
begin
  assert current_setting('teste399.erro') = 'zzz399: zz_rpc_transitoria() falhou ao ser reexecutada (SQLSTATE 55P03)',
    'erro passageiro sobe com nome(args) + SQLSTATE: ' || current_setting('teste399.erro');
  assert not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'zz\_rpc\_%'
                       and position('/* agencias */' in pg_get_functiondef(p.oid)) > 0), 'a migração voltou: nenhuma guarda';
end $$;
drop function public.zz_rpc_transitoria();

-- 2) aplica a zzz399 sobre as amostras (e mais uma vez: idempotente)
\i supabase/sql/zzz399_agencias_rpcs.sql
\i supabase/sql/zzz399_agencias_rpcs.sql

-- 3) catálogo: marcador uma vez nas protegidas, nenhum nas intocadas; definição, dono e grants iguais
do $$
declare r record; d text;
begin
  for r in select a.f, b.def, b.proowner, b.acl from amostra a join antes b using (f) loop
    d := pg_get_functiondef(r.f);
    assert regexp_count(d, 'agencias') = 1, format('%s: marcador %s vezes', r.f, regexp_count(d, 'agencias'));
    assert pg_temp.sem_guarda_retorno(d) = r.def, format('%s: definição mudou além da guarda', r.f);
    assert (select proowner from pg_proc where oid = r.f) = r.proowner, format('%s: dono mudou', r.f);
    assert (select proacl::text from pg_proc where oid = r.f) is not distinct from r.acl, format('%s: grants mudaram', r.f);
  end loop;
  for r in select i.f, b.def, b.acl from intocadas i join antes b using (f) loop
    assert pg_get_functiondef(r.f) = r.def, format('%s: não devia mudar', r.f);
  end loop;
  assert pg_get_userbyid((select proowner from pg_proc where oid = 'public.zz_rpc_conteudos(uuid)'::regprocedure)) = 'zz_rpc_dono',
    'dono zz_rpc_dono mantido';
  assert has_function_privilege('zz_rpc_extra', 'public.zz_rpc_conteudos(uuid)', 'execute'), 'grant extra mantido';
end $$;

-- 3b) a guarda entra como DECLARE logo antes do primeiro BEGIN de topo (e em BEGIN ATOMIC / RETURN vira BEGIN ATOMIC)
do $$
declare s text;
begin
  s := (select prosrc from pg_proc where oid = 'public.zz_rpc_rotulo(text)'::regprocedure);
  assert position(E'  \"e\" text := ''end'';\ndeclare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\nbegin\n  <<interno>>' in s) > 0,
    'rotulo: guarda antes do begin de topo';
  s := (select prosrc from pg_proc where oid = 'public.zz_rpc_maiusc()'::regprocedure);
  assert s = E'#variable_conflict use_column\nDECLARE x int := 41; declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\nBEGIN RETURN x + 1; END;',
    'maiusc: guarda antes do BEGIN';
  s := (select prosrc from pg_proc where oid = 'public.zz_rpc_so_rotulo()'::regprocedure);
  assert s = E'<<so>> declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\nbegin return ''r''; end so',
    'so_rotulo: guarda entre o rótulo e o begin';
  s := (select prosrc from pg_proc where oid = 'public.zz_rpc_json(int)'::regprocedure);
  assert s like E'select public.exige_nao_parceira(); /* agencias */\n%', 'sql: guarda como primeira instrução';
  s := pg_get_functiondef('public.zz_rpc_atom(int)'::regprocedure);
  assert s like E'%BEGIN ATOMIC\n SELECT %exige_nao_parceira() AS "/* agencias */";\n SELECT (p + 10);\nEND\n', 'atom: guarda em BEGIN ATOMIC';
  s := pg_get_functiondef('public.zz_rpc_retorno(int)'::regprocedure);
  assert s like E'%IMMUTABLE STRICT SECURITY DEFINER\nBEGIN ATOMIC\n SELECT %exige_nao_parceira() AS "/* agencias */";\n RETURN (p + 100);\nEND\n',
    'retorno: vira BEGIN ATOMIC com a guarda';
  -- varredura: primeiro BEGIN fora de strings/comentários/aspas/dollar quotes
  assert pg_temp.zzz399_inicio(E'<<l>>\nbegin end') = 7, 'inicio depois do rótulo';
  assert pg_temp.zzz399_inicio(E'declare a text := $x$begin$x$; b text := E''\\'' begin''; "begin" int; --begin\nbegin end') = 76,
    'inicio pula dollar, E'''', aspas e comentário';
end $$;

-- 4) comportamento: parceira recebe 42501; B7, portal e anon igual a antes
create temp table res_depois as
select a.f, u.quem, pg_temp.chamar(u.uid, a.chamada) as r
  from amostra a,
       (values ('AB', '00000000-0000-0000-0000-0000000399a1'::uuid), ('UC', '00000000-0000-0000-0000-0000000399c1'::uuid),
               ('anon', null::uuid), ('AP', '00000000-0000-0000-0000-0000000399a2'::uuid)) u(quem, uid);
do $$
declare v text;
begin
  select string_agg(format('%s %s: %s -> %s', d.f, d.quem, a.r, d.r), '; ') into v
    from res_depois d join res_antes a using (f, quem)
   where d.quem <> 'AP' and d.r is distinct from a.r;
  assert v is null, 'B7/portal/anon mudaram: ' || v;
  select string_agg(format('%s: %s', f, r), '; ') into v from res_depois where quem = 'AP' and r <> 'ERRO:42501';
  assert v is null, 'parceira não recusada: ' || v;
  assert (select n from zz_rpc_log) = 3 + 3000, 'void/procedure: só B7, portal e anon rodaram: ' || (select n from zz_rpc_log);
  -- mensagem da recusa
  perform set_config('teste.uid', '00000000-0000-0000-0000-0000000399a2', false);
  begin
    perform public.zz_rpc_json(1);
    raise exception 'devia recusar';
  exception when insufficient_privilege then
    assert sqlerrm = 'Recurso não liberado para a sua agência.', sqlerrm;
  end;
  -- exceção no bloco de topo não engole a recusa (o tratador não roda); B7 segue no corpo
  assert pg_temp.chamar('00000000-0000-0000-0000-0000000399a2', 'select public.zz_rpc_excecao()') = 'ERRO:42501', 'excecao: recusa passa';
  assert pg_temp.chamar('00000000-0000-0000-0000-0000000399a1', 'select public.zz_rpc_excecao()') = 'corpo', 'excecao: B7 igual';
  -- fecho das políticas: parceira lê 0 linhas (não erro); B7 lê tudo; a política de escrita segue
  assert pg_temp.chamar('00000000-0000-0000-0000-0000000399a2', 'select count(*) from public.zz_rpc_tab') = '0', 'AP: 0 linhas, sem erro';
  assert pg_temp.chamar('00000000-0000-0000-0000-0000000399a1', 'select count(*) from public.zz_rpc_tab') = '2', 'AB: 2 linhas';
  assert pg_temp.chamar('00000000-0000-0000-0000-0000000399a2', 'select count(*) from storage.objects') = '0', 'AP: storage sem erro';
  -- as não liberadas para authenticated continuam sem grant
  assert not has_function_privilege('authenticated', 'public.zz_rpc_sem_grant()', 'execute'), 'sem_grant segue sem grant';
end $$;
select set_config('teste.uid', '', false);

-- limpeza (as views/tabelas dos outros testes não usam estas amostras)
alter function public.minhas_empresas() security invoker;
drop policy zz_rpc_storage on storage.objects;
drop table public.zz_rpc_tab, public.zz_rpc_log;
drop function public.zz_rpc_conteudos(uuid), public.zz_rpc_json(int), public.zz_rpc_void(int), public.zz_pol_raiz(),
  public.zz_pol_meio(), public.zz_pol_folha(), public.zz_rpc_politica(), public.zz_pol_storage(), public.zz_rpc_gatilho(),
  public.zz_rpc_sem_grant(), public.zz_rpc_rotulo(text), public.zz_rpc_maiusc(), public.zz_rpc_excecao(),
  public.zz_rpc_so_rotulo(), public.zz_rpc_quebrada_pl(), public.zz_rpc_quebrada_sql(),
  public.zz_rpc_sobre(int), public.zz_rpc_sobre(text), public.zz_rpc_sobre(boolean), public.zz_rpc_atom(int), public.zz_rpc_retorno(int);
drop procedure public.zz_rpc_proc(int);
revoke all on public.conteudos from zz_rpc_dono;
revoke all on function public.exige_nao_parceira() from zz_rpc_dono;  -- a zzz399 deu ao dono da protegida
revoke usage on schema public from zz_rpc_dono;
drop role zz_rpc_dono;
drop role zz_rpc_extra;
