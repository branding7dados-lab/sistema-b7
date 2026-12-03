-- Asserções da zzz401 (public.agencias_verificar(): verificação de vazamento entre agências)
\set ON_ERROR_STOP 1

-- resultado da verificação; falha (com a lista de erros, só nomes) se não vier o esperado
create or replace function pg_temp.espera_ok(contexto text) returns void language plpgsql as $$
declare v jsonb := public.agencias_verificar();
begin
  if not coalesce((v ->> 'ok')::boolean, false) or v ? 'erro' then
    raise exception '%: esperava ok, veio %', contexto, v;
  end if;
  -- Review Focus 1 como asserção dura aqui (no banco real é só informativo): admin B7 vê exatamente o que é da B7
  if v -> 'paridade_b7' is distinct from '[]'::jsonb then
    raise exception '%: paridade B7 diferente: %', contexto, v -> 'paridade_b7';
  end if;
end $$;
create or replace function pg_temp.espera_erro(contexto text, trecho text) returns void language plpgsql as $$
declare v jsonb := public.agencias_verificar();
begin
  if v ? 'ok' or not v ? 'erro' then raise exception '%: esperava erro, veio %', contexto, v; end if;
  if not exists (select 1 from jsonb_array_elements_text(v -> 'erro') e where position(trecho in e) > 0) then
    raise exception '%: o erro deveria citar "%", veio %', contexto, trecho, v -> 'erro';
  end if;
end $$;
-- nada da verificação pode sobrar
create or replace function pg_temp.nada_sobrou(contexto text) returns void language plpgsql as $$
begin
  if exists (select 1 from agencias where nome = 'P_VERIF') then raise exception '%: sobrou a agência P_VERIF', contexto; end if;
  if exists (select 1 from perfis where id in ('00000000-0000-0000-0000-0000000000ff', '00000000-0000-0000-0000-0000000000fe')) then
    raise exception '%: sobrou perfil de verificação', contexto;
  end if;
  if exists (select 1 from clientes where nome = 'P_VERIF') then raise exception '%: sobrou cliente de verificação', contexto; end if;
  if current_user <> 'postgres' then raise exception '%: o papel não voltou (%)', contexto, current_user; end if;
  if coalesce(current_setting('teste.uid', true), '') <> '' or coalesce(current_setting('request.jwt.claims', true), '') <> ''
     or coalesce(current_setting('request.jwt.claim.sub', true), '') <> '' then
    raise exception '%: sobrou sessão simulada', contexto;
  end if;
end $$;

-- 0) a função existe, não roda com direitos de dono e não é executável por authenticated/anon
do $$ begin
  if to_regprocedure('public.agencias_verificar()') is null then raise exception 'agencias_verificar() não existe'; end if;
  if has_function_privilege('authenticated', 'public.agencias_verificar()', 'execute')
     or has_function_privilege('anon', 'public.agencias_verificar()', 'execute')
     or has_function_privilege('service_role', 'public.agencias_verificar()', 'execute') then
    raise exception 'agencias_verificar() não pode ser executável por authenticated/anon/service_role';
  end if;
  -- lista de funções aceitas sem guarda: vazia, RLS ligado sem política, sem nenhum grant
  if to_regclass('public.agencias_funcoes_sem_guarda') is null then raise exception 'agencias_funcoes_sem_guarda não existe'; end if;
  if exists (select 1 from public.agencias_funcoes_sem_guarda) then raise exception 'agencias_funcoes_sem_guarda devia vir vazia'; end if;
  if not (select relrowsecurity from pg_class where oid = 'public.agencias_funcoes_sem_guarda'::regclass)
     or exists (select 1 from pg_policy where polrelid = 'public.agencias_funcoes_sem_guarda'::regclass) then
    raise exception 'agencias_funcoes_sem_guarda: RLS ligado e sem política';
  end if;
  if exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) q, unnest(array['select', 'insert', 'update', 'delete']) k
              where has_table_privilege(q, 'public.agencias_funcoes_sem_guarda', k)) then
    raise exception 'agencias_funcoes_sem_guarda não pode ter grant para anon/authenticated/service_role';
  end if;
end $$;

-- 1) com tudo aplicado: ok, e nada sobra
select pg_temp.espera_ok('tudo aplicado');
select pg_temp.nada_sobrou('depois do ok');

-- 1b) CHECKs do banco real que o esboço não traz (o inventário não copia restrições; ver supabase/sql/migration_auth.sql,
--     migration_funcoes_e_acessos.sql, migration_cargos_e_modos.sql, migration_perfil_status.sql,
--     migration_projetos_avulsos.sql). NOT VALID: valem para as linhas novas (as da verificação), sem exigir
--     que as linhas dos outros testes as cumpram. Tudo numa transação desfeita (os testes seguintes não as têm).
begin;
alter table public.perfis
  add constraint perfis_papel_valido check (papel in ('admin', 'coordenador', 'designer', 'videomaker', 'cliente')) not valid,
  add constraint perfis_estado_valido check (estado in ('ativa', 'desativada', 'removida')) not valid,
  add constraint perfis_username_formato check (username ~ '^[a-zA-Z0-9._-]{3,32}$') not valid,
  add constraint perfis_funcao_valida check (funcao is null or funcao in ('coordenador', 'designer', 'videomaker')) not valid,
  add constraint perfis_modelo_coerente check (
    (papel = 'cliente' and eh_admin = false and funcao is null)
    or (papel = 'admin' and eh_admin = true)
    or (papel in ('coordenador', 'designer', 'videomaker') and eh_admin = false and funcao = papel)) not valid,
  add constraint perfis_funcoes_adicionais_validas check (funcoes_adicionais <@ array['coordenador','designer','videomaker']::text[]) not valid,
  add constraint perfis_status_recado_tam check (status_recado is null or char_length(status_recado) <= 80) not valid;
alter table public.clientes
  add constraint clientes_servico_valido check (servico in ('ativo', 'pausado', 'cancelado')) not valid,
  add constraint clientes_modo_chk check (modo ~ '^(linha|semana|roteiros)(,(linha|semana|roteiros))*$') not valid,
  add constraint clientes_contrato_ok check (contrato in ('mensal', 'avulso')) not valid;
select pg_temp.espera_ok('com as CHECKs do banco real');
select pg_temp.nada_sobrou('com as CHECKs do banco real');
--    uma CHECK que a verificação não cumpre: erro com o NOME da restrição (sem valores)
alter table public.perfis add constraint zz_recusa_verificacao check (nome <> 'Verificação agências') not valid;
select pg_temp.espera_erro('CHECK que recusa', 'não consegui criar usuário de verificação (SQLSTATE 23514, restrição zz_recusa_verificacao)');
rollback;

-- 2) Review Focus 1 (paridade): tabela com client_id sob a camada, com linhas da B7, nula, órfã e de parceira.
--    AB vê as da B7 + nula + órfã = o que o postgres conta filtrando pela B7: ok.
insert into agencias (id, nome, modulos) values ('00000000-0000-0000-0000-0000000401e0', 'P1 verificação', array['clientes']);
insert into clientes (id, nome) values ('00000000-0000-0000-0000-000000401cb0', 'CB verificação');
insert into clientes (id, nome, agencia_id) values ('00000000-0000-0000-0000-000000401cf0', 'CP verificação', '00000000-0000-0000-0000-0000000401e0');
create table public.zz_paridade (client_id uuid);
alter table public.zz_paridade enable row level security;
create policy zz_paridade_todos on public.zz_paridade as permissive for all to public using (true) with check (true);
grant select on public.zz_paridade to authenticated;
\i supabase/sql/zzz397_agencias_camada.sql
insert into public.zz_paridade values
  ('00000000-0000-0000-0000-000000401cb0'), ('00000000-0000-0000-0000-000000401cb0'), (null),
  ('00000000-0000-0000-0000-000000401999'), ('00000000-0000-0000-0000-000000401cf0');
select pg_temp.espera_ok('paridade com nula/órfã/parceira');
--    uma regra que esconde da AB linhas da B7 (a nula fica): AB vê 1, o postgres conta 4 (2 CB, nula, órfã) → só informativo
--    (permissivas podem esconder linhas de um admin de propósito): continua ok, com a diferença em paridade_b7
begin;
create policy zz_esconde on public.zz_paridade as restrictive for select to authenticated using (client_id is null);
do $$
declare v jsonb := public.agencias_verificar();
begin
  if not coalesce((v ->> 'ok')::boolean, false) or v ? 'erro' then raise exception 'paridade só informativa: veio %', v; end if;
  if not (v -> 'paridade_b7') @> '[{"tabela": "zz_paridade", "ab": 1, "esperado": 4}]'::jsonb then
    raise exception 'paridade_b7 deveria trazer zz_paridade (1 de 4): %', v -> 'paridade_b7';
  end if;
end $$;
rollback;
--    camada com defeito que deixa a B7 ver a linha da parceira (CP): erro de vazamento ao contrário (bloqueia)
begin;
drop policy agencia_camada on public.zz_paridade;
create policy agencia_camada on public.zz_paridade as restrictive for all to public
  using ((select not public.sou_parceira()) or client_id in (select public.clientes_da_minha_agencia()));
select pg_temp.espera_erro('B7 vê linha de parceira', 'zz_paridade (admin B7 vê 1 linhas de parceira)');
rollback;
drop table public.zz_paridade;

-- 3) tabela nova sem a camada, legível por authenticated, com uma linha de CB: erro citando vazou
create table public.vazou (client_id uuid);
grant select on public.vazou to authenticated;
insert into public.vazou values ('00000000-0000-0000-0000-000000401cb0');
select pg_temp.espera_erro('tabela sem camada', 'vazou');
select pg_temp.nada_sobrou('depois do erro');
drop table public.vazou;

-- 4) função security definer sem a guarda, executável por authenticated: erro citando o nome
begin;
create function public.zz_sem_guarda() returns int language sql security definer as $$ select 1 $$;
grant execute on function public.zz_sem_guarda() to authenticated;
select pg_temp.espera_erro('função sem guarda', 'zz_sem_guarda() (sem guarda)');
--    a mesma, listada em agencias_funcoes_sem_guarda: ok, e aparece (só) em sem_guarda_aceitas
insert into public.agencias_funcoes_sem_guarda (assinatura, motivo) values ('public.zz_sem_guarda()', 'teste');
do $$
declare v jsonb := public.agencias_verificar();
begin
  if not coalesce((v ->> 'ok')::boolean, false) or v ? 'erro' then raise exception 'aceita na lista: esperava ok, veio %', v; end if;
  if v -> 'sem_guarda_aceitas' <> '["zz_sem_guarda()"]'::jsonb then
    raise exception 'sem_guarda_aceitas deveria listar zz_sem_guarda(): %', v -> 'sem_guarda_aceitas';
  end if;
end $$;
rollback;
--    de outra linguagem (a zzz399 não protege): também é erro, salvo na lista
begin;
create function public.zz_sem_guarda_c(int) returns int language internal security definer as 'int4inc';
select pg_temp.espera_erro('outra linguagem sem guarda', 'zz_sem_guarda_c(integer) (sem guarda; linguagem internal)');
rollback;
--    escritas à mão como em supabase/sql/AGENCIAS.md (Regra 2): as três formas passam na verificação
begin;
create function public.zz_doc_pl(p uuid) returns int
language plpgsql security definer set search_path = public as $$
declare
  n int;
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  return 1;
end $$;
create function public.zz_doc_sql(p uuid) returns int
language sql security definer as $$select public.exige_nao_parceira(); /* agencias */
select 1
$$;
create function public.zz_doc_atom(p int) returns int
language sql security definer
begin atomic
  select public.exige_nao_parceira() as "/* agencias */";
  select p + 1;
end;
select pg_temp.espera_ok('formas do AGENCIAS.md');
rollback;


-- 5) view de dono (embrulhada pela zzz398) sem o marcador: erro citando o nome
begin;
do $$
declare v record;
begin
  select c.relname, pg_get_viewdef(c.oid) as def into v from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind = 'v' and position('/* agencias */' in pg_get_viewdef(c.oid)) > 0
   order by c.relname limit 1;
  if v.relname is null then raise exception 'pré: nenhuma view embrulhada'; end if;
  execute format('create or replace view public.%I as %s', v.relname,
                 replace(regexp_replace(v.def, ';\s*$', ''), '''/* agencias */''::text', '''/* removido */''::text'));
  perform set_config('teste401.view', v.relname, true);
end $$;
select pg_temp.espera_erro('view sem marcador', current_setting('teste401.view'));
rollback;

-- 6) perfis com FK para auth.users (como no banco real), e um gatilho que cria o perfil ao criar o usuário
begin;
create table auth.users (id uuid primary key, aud text not null, criado_em timestamptz not null default now());
insert into auth.users (id, aud) select id, 'x' from public.perfis;
alter table public.perfis add constraint zz_perfis_users foreign key (id) references auth.users (id);
create function pg_temp.zz_novo_usuario() returns trigger language plpgsql as $$
begin
  insert into public.perfis (id, nome, username) values (new.id, 'novo', 'novo_' || new.id);
  return new;
end $$;
create trigger zz_novo_usuario after insert on auth.users for each row execute function pg_temp.zz_novo_usuario();
select pg_temp.espera_ok('com FK para auth.users');
select pg_temp.nada_sobrou('com FK para auth.users');
do $$ begin
  if exists (select 1 from auth.users where id in ('00000000-0000-0000-0000-0000000000ff', '00000000-0000-0000-0000-0000000000fe')) then
    raise exception 'sobrou usuário de verificação em auth.users';
  end if;
end $$;
--    coluna obrigatória que a verificação não sabe preencher: erro claro (nunca passa calada)
alter table auth.users add column exigido int not null default 0;
alter table auth.users alter column exigido drop default;
select pg_temp.espera_erro('auth.users com coluna obrigatória desconhecida', 'não consegui criar usuário de verificação');
rollback;

-- limpeza do que este teste criou
delete from clientes where id in ('00000000-0000-0000-0000-000000401cb0', '00000000-0000-0000-0000-000000401cf0');
delete from agencias where id = '00000000-0000-0000-0000-0000000401e0';
select pg_temp.nada_sobrou('fim');
