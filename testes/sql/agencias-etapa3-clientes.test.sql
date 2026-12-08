-- Asserções da zzz405 (etapa 3, tarefa 3: dono do cliente, nome por agência e camada por módulo).
-- Roda DEPOIS da zzz402 em diante (o agencias.sh aplica as novas pelo aplicador e só então roda agencias-etapa[2-9]*).
-- Monta o que o banco real tem e o esboço não (índice global de nome, gatilhos de clientes que gravam clientes_interno
-- e auditoria, com o dono que a zzz404 deu) e reaplica a zzz405 (\i), como aconteceria no banco real. Tudo numa
-- transação desfeita no fim: não deixa dado para os testes seguintes.
\set ON_ERROR_STOP 1
begin;

-- chama p_sql como p_uid (authenticated; nulo = anon); devolve o resultado em texto ou 'ERRO:<sqlstate>:<mensagem>'
create or replace function pg_temp.chamar(p_uid uuid, p_sql text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('teste.uid', coalesce(p_uid::text, ''), false);
  begin
    if p_uid is null then set role anon; else set role authenticated; end if;
    execute p_sql into r;
    reset role;
  exception when others then
    reset role;
    return 'ERRO:' || sqlstate || ':' || sqlerrm;
  end;
  return coalesce(r, '(nulo)');
end $$;
create or replace function pg_temp.sem_sessao(p_sql text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('teste.uid', '', false);
  begin
    execute p_sql into r;
  exception when others then
    return 'ERRO:' || sqlstate || ':' || sqlerrm;
  end;
  return coalesce(r, '(nulo)');
end $$;
create or replace function pg_temp.dono(f regprocedure) returns text language sql as $$
  select pg_get_userbyid(proowner)::text from pg_proc where oid = f
$$;
do $$ begin perform set_config('teste.uid', '', false); end $$;

-- ===== o banco real antes da zzz405 (o esboço não tem) =====
-- índice global de nome (supabase/sql/supabase_setup.sql:60-61) e o padrão B7 de agencia_id (zzz396)
drop index if exists public.clientes_nome_unico;
create unique index clientes_nome_unico on public.clientes (lower(btrim(nome)));
alter table public.clientes alter column agencia_id set default '00000000-0000-0000-0000-0000000000b7';
-- _clientes_separar_interno: a definição de supabase/sql/migration_portal_notas_internas.sql, do agencias_dono (zzz404)
create unique index if not exists clientes_interno_client_id_zz on public.clientes_interno (client_id);   -- o esboço não tem o PK
create or replace function public._clientes_separar_interno()
 returns trigger language plpgsql security definer set search_path to 'public'
as $function$
/* zzz237: observacoes, servico_nota_interna e whatsapp_grupo não ficam na
   linha de clientes (que o cliente lê): vão para clientes_interno. */
declare
  t_obs boolean := new.observacoes is not null and (tg_op = 'INSERT' or new.observacoes is distinct from old.observacoes);
  t_nota boolean := new.servico_nota_interna is not null and (tg_op = 'INSERT' or new.servico_nota_interna is distinct from old.servico_nota_interna);
  t_wa boolean := new.whatsapp_grupo is not null and (tg_op = 'INSERT' or new.whatsapp_grupo is distinct from old.whatsapp_grupo);
begin
  if t_obs or t_nota or t_wa then
    insert into public.clientes_interno as ci (client_id, observacoes, servico_nota_interna, whatsapp_grupo)
    values (new.id, case when t_obs then new.observacoes end, case when t_nota then new.servico_nota_interna end,
            case when t_wa then new.whatsapp_grupo end)
    on conflict (client_id) do update set
      observacoes = case when t_obs then excluded.observacoes else ci.observacoes end,
      servico_nota_interna = case when t_nota then excluded.servico_nota_interna else ci.servico_nota_interna end,
      whatsapp_grupo = case when t_wa then excluded.whatsapp_grupo else ci.whatsapp_grupo end,
      updated_at = now();
  end if;
  new.observacoes := null; new.servico_nota_interna := null; new.whatsapp_grupo := null;
  return new;
end $function$;
revoke all on function public._clientes_separar_interno() from public, anon, authenticated;
alter function public._clientes_separar_interno() owner to agencias_dono;
drop trigger if exists aa_clientes_separar_interno on public.clientes;
create trigger aa_clientes_separar_interno before insert or update on public.clientes
  for each row execute function public._clientes_separar_interno();
-- _auditar_cliente_excluido (corpo só no banco real): grava em auditoria (sem cliente, fechada para a parceira)
create or replace function public._auditar_cliente_excluido()
 returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  insert into public.auditoria (acao, alvo_tipo, alvo_id, alvo_descricao) values ('cliente_excluido', 'cliente', old.id, old.nome);
  return old;
end $$;
revoke all on function public._auditar_cliente_excluido() from public, anon, authenticated;
alter function public._auditar_cliente_excluido() owner to agencias_dono;
drop trigger if exists zz_auditar_cliente on public.clientes;
create trigger zz_auditar_cliente after delete on public.clientes
  for each row execute function public._auditar_cliente_excluido();
-- _clientes_trava_exclusao (corpo só no banco real): a trava do super admin via limite_admin, que tem a guarda da zzz399
-- (aqui: recusa toda parceira, como a guarda). Com o WHEN B7 da zzz405, a parceira exclui o cliente dela.
create or replace function public._clientes_trava_exclusao()
 returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.exige_nao_parceira();
  return old;
end $$;
revoke all on function public._clientes_trava_exclusao() from public, anon, authenticated;
alter function public._clientes_trava_exclusao() owner to agencias_dono;
drop trigger if exists zz_trava_exclusao_cliente on public.clientes;
create trigger zz_trava_exclusao_cliente before delete on public.clientes
  for each row execute function public._clientes_trava_exclusao();
-- o portal só lê o próprio cliente (no esboço as permissivas de clientes são "true")
-- (não precisa: o portal é livre na camada; o teste só confere que a camada não o corta)

-- ===== a zzz405 de novo (no banco real ela acha o índice global e os gatilhos acima) =====
\i supabase/sql/zzz405_agencias_clientes.sql

-- ===== cenário =====
-- P = parceira com modulos {clientes} · pa = admin de P · pc = coordenador de P · pp = portal de P
-- ab = admin da B7 · cb = cliente da B7 "Padaria Sol"
insert into agencias (id, nome, modulos) values ('00000000-0000-0000-0000-0000000405aa', 'P clientes', '{clientes}');
insert into perfis (id, nome, username, papel, eh_admin, funcao, agencia_id) values
  ('00000000-0000-0000-0000-0000000405a1', 'Admin B7 cli', 'e5_ab', 'admin', true, null, '00000000-0000-0000-0000-0000000000b7'),
  ('00000000-0000-0000-0000-0000000405b1', 'Admin P cli', 'e5_pa', 'admin', true, null, '00000000-0000-0000-0000-0000000405aa'),
  ('00000000-0000-0000-0000-0000000405b2', 'Coord P cli', 'e5_pc', 'coordenador', false, 'coordenador', '00000000-0000-0000-0000-0000000405aa'),
  ('00000000-0000-0000-0000-0000000405b3', 'Portal P cli', 'e5_pp', 'cliente', false, null, '00000000-0000-0000-0000-0000000405aa');
insert into clientes (id, nome, agencia_id) values
  ('00000000-0000-0000-0000-0000000405cb', 'Padaria Sol', '00000000-0000-0000-0000-0000000000b7');
update clientes_interno set observacoes = 'nota cb' where client_id = '00000000-0000-0000-0000-0000000405cb';
insert into produtos (client_id, nome) values ('00000000-0000-0000-0000-0000000405cb', 'produto cb');

-- ===== estrutura =====
do $$ begin
  assert (select count(*) from pg_class where relname = 'clientes_nome_unico' and relnamespace = 'public'::regnamespace) = 1
     and (select indexdef from pg_indexes where schemaname = 'public' and indexname = 'clientes_nome_unico') like '%(agencia_id, lower(btrim(nome)))%'
     and (select indisunique from pg_index where indexrelid = 'public.clientes_nome_unico'::regclass),
    'índice: clientes_nome_unico por (agencia_id, lower(btrim(nome)))';
  assert not exists (select 1 from pg_indexes where schemaname = 'public' and tablename = 'clientes'
                      and indexname <> 'clientes_nome_unico' and indexdef like '%lower(btrim(nome))%'),
    'índice: o global saiu';
  assert pg_temp.dono('public.clientes_agencia_dono()') = 'agencias_dono', 'gatilho clientes_agencia_dono do agencias_dono';
  assert (select p.prosecdef from pg_proc p where p.oid = 'public.clientes_agencia_dono()'::regprocedure), 'clientes_agencia_dono é security definer';
  assert exists (select 1 from pg_trigger where tgrelid = 'public.clientes'::regclass and tgname = 'clientes_agencia_dono'),
    'gatilho clientes_agencia_dono em clientes';
  assert pg_temp.dono('public.agencia_libera_tabela(text)') = 'postgres'
     and exists (select 1 from agencias_funcoes_dono_postgres where funcao = 'public.agencia_libera_tabela(text)'::regprocedure),
    'agencia_libera_tabela: do postgres (fecho das políticas)';
  assert pg_temp.dono('public._clientes_separar_interno()') = 'postgres'
     and (select motivo from agencias_funcoes_dono_postgres where funcao = 'public._clientes_separar_interno()'::regprocedure)
         = 'gatilho que grava só a linha do próprio cliente',
    '_clientes_separar_interno: do postgres, com o motivo';
  assert (select count(*) from regexp_matches(pg_get_functiondef('public._clientes_separar_interno()'::regprocedure), 'zzz405', 'g')) = 1,
    '_clientes_separar_interno: uma guarda só (idempotente)';
  assert (select array_agg(tabela order by tabela) from agencias_tabelas_modulo where modulo = 'clientes')
         = array['atividades', 'cliente_inteligencia', 'cliente_marca', 'cliente_responsaveis', 'clientes', 'clientes_interno', 'clientes_resumo',
                 'notificacoes', 'perfil_clientes', 'produtos', 'provas', 'servico_historico'],
    'mapa: módulo clientes';
  assert (select relrowsecurity from pg_class where oid = 'public.agencias_tabelas_modulo'::regclass), 'mapa com RLS';
  assert not has_table_privilege('authenticated', 'public.agencias_tabelas_modulo', 'select')
     and not has_table_privilege('anon', 'public.agencias_tabelas_modulo', 'select'), 'mapa sem grants';
  -- toda tabela com cliente e clientes têm o termo do módulo; perfis não
  assert not exists (
    select 1 from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
       and (c.relname = 'clientes' or exists (select 1 from pg_attribute a where a.attrelid = c.oid and a.attnum > 0
              and not a.attisdropped and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype))
       and not exists (select 1 from pg_policy p where p.polrelid = c.oid and p.polname = 'agencia_camada'
                        and pg_get_expr(p.polqual, p.polrelid) like format('%%agencia_libera_tabela(%L::text)%%', c.relname)
                        and pg_get_expr(p.polwithcheck, p.polrelid) like format('%%agencia_libera_tabela(%L::text)%%', c.relname))),
    'camada: toda tabela com cliente (e clientes) tem o termo do módulo';
  assert (select pg_get_expr(p.polqual, p.polrelid) from pg_policy p where p.polrelid = 'public.perfis'::regclass and p.polname = 'agencia_camada')
         not like '%agencia_libera_tabela%', 'camada: perfis sem o termo';
  -- a expressão é a da zzz404 mais o termo: o construtor devolve a mesma coisa que está na política
  assert public.agencias_camada_expr('public.produtos') like '%clientes_da_agencia_da_sessao%'
     and public.agencias_camada_expr('public.produtos') like '%agencia_libera_tabela(''produtos'')%'
     and public.agencias_camada_expr('public.trends') like '%agencia_libera_tabela(''trends'')%',
    'construtor da expressão';
  assert not has_function_privilege('authenticated', 'public.agencias_camada_expr(regclass)', 'execute'), 'construtor só do dono';
end $$;

-- ===== a) a parceira cria cliente: cai na agência dela, clientes_interno criado =====
do $$
declare r text;
begin
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$insert into public.clientes (id, nome, observacoes) values ('00000000-0000-0000-0000-0000000405c1', 'Padaria Sol', 'nota p')
       returning agencia_id::text$q$);
  assert r = '00000000-0000-0000-0000-0000000405aa', 'a) parceira cria cliente sem agencia_id e ele é dela: ' || r;
  assert (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000405c1') = 'nota p',
    'a) clientes_interno criado';
  assert (select observacoes from clientes where id = '00000000-0000-0000-0000-0000000405c1') is null, 'a) observacoes fora da linha';
  -- b) mesmo nome na mesma agência: 23505 (a tela traduz pelo nome do índice)
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$insert into public.clientes (nome) values ('padaria sol ') returning 'ok'$q$);
  assert r like 'ERRO:23505:%clientes_nome_unico%', 'b) nome repetido na agência: ' || r;
  -- c) agência explícita de outra: 42501
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$insert into public.clientes (nome, agencia_id) values ('Outro', '00000000-0000-0000-0000-0000000000b7') returning 'ok'$q$);
  assert r like 'ERRO:42501:%', 'c) parceira com agencia_id da B7: ' || r;
  -- a própria agência explícita: ok
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$insert into public.clientes (id, nome, agencia_id) values ('00000000-0000-0000-0000-0000000405c2', 'Explícito P', '00000000-0000-0000-0000-0000000405aa') returning 'ok'$q$);
  assert r = 'ok', 'c) parceira com a própria agência explícita: ' || r;
  -- o id de um cliente da B7 com "on conflict do nothing" não reescreve o clientes_interno da B7 (gatilho do postgres)
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$insert into public.clientes (id, nome, observacoes) values ('00000000-0000-0000-0000-0000000405cb', 'x', 'sobrescrito')
       on conflict do nothing returning 'ok'$q$);
  assert r like 'ERRO:42501:%', 'parceira com id da B7 e on conflict: ' || r;
  assert (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000405cb') = 'nota cb', 'clientes_interno da B7 intacto';
  -- update do próprio cliente continua gravando clientes_interno; o da B7 não é alcançado
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$update public.clientes set observacoes = 'nota p2' where id = '00000000-0000-0000-0000-0000000405c1' returning 'ok'$q$);
  assert r = 'ok' and (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000405c1') = 'nota p2',
    'parceira: update do próprio cliente: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$with x as (update public.clientes set observacoes = 'x' where id = '00000000-0000-0000-0000-0000000405cb' returning 1) select count(*)::text from x$q$);
  assert r = '0' and (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000405cb') = 'nota cb',
    'parceira: update do cliente da B7 não alcança nada: ' || r;
  -- clientes_resumo (a lista da tela de Clientes): os dela, nenhum da B7
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$select count(*) filter (where id = '00000000-0000-0000-0000-0000000405c1')::text || '/' || count(*) filter (where id = '00000000-0000-0000-0000-0000000405cb')::text from public.clientes_resumo$q$);
  assert r = '1/0', 'clientes_resumo: a parceira lê o cliente dela e nenhum da B7: ' || r;
  -- o coordenador da parceira vê os clientes dela (e só eles)
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b2', $q$select string_agg(nome, ',' order by nome) from public.clientes$q$);
  assert r = 'Explícito P,Padaria Sol', 'coordenador de P: só os clientes de P: ' || r;
end $$;

-- ===== d) módulo clientes liberado: tabelas do mapa abertas, as outras com cliente fechadas =====
insert into produtos (client_id, nome) values ('00000000-0000-0000-0000-0000000405c1', 'produto p');
insert into notificacoes (destinatario_id, tipo, titulo, evento_id, client_id) values
  ('00000000-0000-0000-0000-0000000405b1', 'aviso', 'da pa sem cliente', gen_random_uuid(), null),
  ('00000000-0000-0000-0000-0000000405a1', 'aviso', 'do ab sem cliente', gen_random_uuid(), null),
  ('00000000-0000-0000-0000-0000000405b1', 'aviso', 'da pa com cliente', gen_random_uuid(), '00000000-0000-0000-0000-0000000405c1');
do $$
declare r text; t text; n int := 0;
begin
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$select count(*)::text from public.produtos where client_id = '00000000-0000-0000-0000-0000000405c1'$q$);
  assert r = '1', 'd) parceira lê produtos do próprio cliente: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select count(*)::text from public.produtos$q$);
  assert r = '1', 'd) parceira não lê produtos da B7: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select string_agg(titulo, ',' order by titulo) from public.notificacoes$q$);
  assert r = 'da pa com cliente,da pa sem cliente', 'notificações: a parceira vê as dela, inclusive sem cliente: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1',
    $q$select count(*)::text from public.notificacoes where titulo = 'do ab sem cliente'$q$);
  assert r = '1', 'notificações: B7 igual: ' || r;
  foreach t in array array['gravacoes', 'roteiros', 'conteudos', 'linhas_editoriais', 'aprovacoes', 'ideias', 'trends'] loop
    -- uma linha do cliente dela (como postgres), quando a tabela aceita só o client_id
    begin
      execute format('insert into public.%I (client_id) values (%L)', t, '00000000-0000-0000-0000-0000000405c1');
      n := n + 1;
    exception when others then null;
    end;
    r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
      format('select count(*)::text from public.%I where client_id = %L', t, '00000000-0000-0000-0000-0000000405c1'));
    assert r = '0', format('d) %s fechada para a parceira sem o módulo: %s', t, r);
    r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
      format('insert into public.%I (client_id) values (%L) returning ''ok''', t, '00000000-0000-0000-0000-0000000405c1'));
    assert r like 'ERRO:42501:%', format('d) insert em %s pela parceira: %s', t, r);
  end loop;
  assert n > 0, 'd) ao menos uma tabela fechada recebeu linha do cliente dela';
  assert public.agencias_camada_expr('public.gravacoes') is not null;
  -- e com o módulo, a B7 continua lendo as dela
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1', $q$select count(*)::text from public.produtos where client_id = '00000000-0000-0000-0000-0000000405cb'$q$);
  assert r = '1', 'B7 lê os próprios produtos: ' || r;
  -- o mapa não é lido pela parceira nem pela B7
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select count(*)::text from public.agencias_tabelas_modulo$q$);
  assert r like 'ERRO:42501:%', 'mapa: parceira não lê: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select public.agencia_libera_tabela('produtos')::text || public.agencia_libera_tabela('gravacoes')::text$q$);
  assert r = 'truefalse', 'agencia_libera_tabela da parceira: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1', $q$select public.agencia_libera_tabela('gravacoes')::text$q$);
  assert r = 'true', 'agencia_libera_tabela da B7: ' || r;
end $$;

-- ===== f) storage client-logos =====
insert into storage.objects (bucket_id, name) values ('client-logos', '00000000-0000-0000-0000-0000000405cb/b7.png');
do $$
declare r text;
begin
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$insert into storage.objects (bucket_id, name) values ('client-logos', '00000000-0000-0000-0000-0000000405c1/x.png') returning 'ok'$q$);
  assert r = 'ok', 'f) upload no logo do cliente dela: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$insert into storage.objects (bucket_id, name) values ('client-logos', '00000000-0000-0000-0000-0000000405cb/x.png') returning 'ok'$q$);
  assert r like 'ERRO:42501:%', 'f) upload na pasta do cliente da B7: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$insert into storage.objects (bucket_id, name) values ('client-logos', 'novos/x.png') returning 'ok'$q$);
  assert r like 'ERRO:42501:%', 'f) upload em novos/: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$insert into storage.objects (bucket_id, name) values ('design-files', '00000000-0000-0000-0000-0000000405c1/x.png') returning 'ok'$q$);
  assert r like 'ERRO:42501:%', 'f) outro bucket com a pasta do cliente dela: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select string_agg(name, ',') from storage.objects where bucket_id = 'client-logos'$q$);
  assert r = '00000000-0000-0000-0000-0000000405c1/x.png', 'f) parceira lê só o logo do cliente dela: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1', $q$select count(*)::text from storage.objects where name like '00000000-0000-0000-0000-0000000405cb/%'$q$);
  assert r = '1', 'f) B7 igual: ' || r;
end $$;

-- ===== views de dono com cliente: o termo do módulo também vale (Fix 1) =====
insert into conteudos (client_id, titulo, visivel_cliente) values
  ('00000000-0000-0000-0000-0000000405c1', 'conteúdo p', true), ('00000000-0000-0000-0000-0000000405cb', 'conteúdo cb', true);
insert into status_semanais (id, client_id, semana_inicio, semana_fim, publicado_em) values
  ('00000000-0000-0000-0000-0000000405e1', '00000000-0000-0000-0000-0000000405c1', current_date, current_date, now()),
  ('00000000-0000-0000-0000-0000000405e2', '00000000-0000-0000-0000-0000000405cb', current_date, current_date, now());
insert into status_itens (report_id, titulo) values
  ('00000000-0000-0000-0000-0000000405e1', 'item p'), ('00000000-0000-0000-0000-0000000405e2', 'item cb');
-- o portal de P é dono do cliente dele (as views filtram por posso_ver_cliente, real no esboço: esbocos-agencias-portal.sql)
insert into perfil_clientes (perfil_id, client_id, papel) values ('00000000-0000-0000-0000-0000000405b3', '00000000-0000-0000-0000-0000000405c1', 'dono');
do $$
declare r text; v text;
begin
  foreach v in array array['conteudos_portal', 'status_itens_portal'] loop
    assert position('/* agencias modulo */' in pg_get_viewdef(('public.' || v)::regclass)) > 0, v || ': com o termo do módulo';
  end loop;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select count(*)::text from public.conteudos_portal$q$);
  assert r = '0', 'view: admin de P não lê conteudos_portal (módulo fechado): ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b2', $q$select count(*)::text from public.status_itens_portal$q$);
  assert r = '0', 'view: coordenador de P não lê status_itens_portal: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select count(*)::text from public.status_itens_portal$q$);
  assert r = '0', 'view: admin de P não lê status_itens_portal: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b3',
    $q$select count(*)::text from public.conteudos_portal where client_id = '00000000-0000-0000-0000-0000000405c1'$q$);
  assert r = '1', 'view: portal de P lê os conteúdos do cliente dele: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b3',
    $q$select count(*)::text from public.status_itens_portal where report_id = '00000000-0000-0000-0000-0000000405e1'$q$);
  assert r = '1', 'view: portal de P lê os itens do cliente dele: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1',
    $q$select count(*)::text || '/' || count(*) filter (where client_id = '00000000-0000-0000-0000-0000000405c1')::text from public.conteudos_portal where titulo in ('conteúdo p', 'conteúdo cb')$q$);
  assert r = '1/0', 'view: B7 igual (só o dela): ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1',
    $q$select count(*)::text from public.status_itens_portal where report_id in ('00000000-0000-0000-0000-0000000405e1', '00000000-0000-0000-0000-0000000405e2')$q$);
  assert r = '1', 'view: B7 igual em status_itens_portal: ' || r;
end $$;

-- ===== gatilhos de clientes com o postgres e um uid sobrando (Fix 3) =====
do $$
declare r text;
begin
  -- o postgres (passa por cima do RLS) com o uid do admin da B7 na sessão atualiza cliente de P: sem 42501
  perform set_config('teste.uid', '00000000-0000-0000-0000-0000000405a1', false);
  update clientes set observacoes = 'nota pg' where id = '00000000-0000-0000-0000-0000000405c1';
  -- e com um uid sem perfil
  perform set_config('teste.uid', '00000000-0000-0000-0000-0000000405ff', false);
  update clientes set observacoes = 'nota pg2' where id = '00000000-0000-0000-0000-0000000405cb';
  perform set_config('teste.uid', '', false);
  assert (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000405c1') = 'nota pg'
     and (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000405cb') = 'nota pg2',
    'postgres com uid sobrando grava clientes_interno';
  update clientes_interno set observacoes = 'nota cb' where client_id = '00000000-0000-0000-0000-0000000405cb';
  -- a mensagem padrão
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$insert into public.clientes (nome, agencia_id) values ('Outro 2', '00000000-0000-0000-0000-0000000000b7') returning 'ok'$q$);
  assert r = 'ERRO:42501:Recurso não liberado para a sua agência.', 'mensagem padrão: ' || r;
  -- o que é só do dono não fica com o agencias_dono (Fix 4)
  assert not has_table_privilege('agencias_dono', 'public.agencias_tabelas_modulo', 'select')
     and not has_table_privilege('agencias_dono', 'public.agencias_tabelas_modulo', 'insert')
     and not has_function_privilege('agencias_dono', 'public.agencias_camada_expr(regclass)', 'execute')
     and not has_function_privilege('agencias_dono', 'public.agencias_camada_aplicar(regclass)', 'execute'),
    'agencias_dono sem o mapa e sem o construtor';
  assert not exists (select 1 from public.agencias_dono_negados() where nome = 'agencias_tabelas_modulo'), 'mapa fora dos negados';
end $$;

-- ===== g/h) B7 =====
do $$
declare r text;
begin
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1', $q$select count(*)::text from public.clientes where agencia_id <> '00000000-0000-0000-0000-0000000000b7'$q$);
  assert r = '0', 'g) B7 não vê cliente de P: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1', $q$select count(*)::text from public.clientes where nome = 'Padaria Sol'$q$);
  assert r = '1', 'g) B7 vê só a Padaria Sol dela: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1',
    $q$insert into public.clientes (id, nome, observacoes) values ('00000000-0000-0000-0000-0000000405d1', 'Padaria Sol 2', 'nota b7') returning agencia_id::text$q$);
  assert r = '00000000-0000-0000-0000-0000000000b7', 'h) B7 cria cliente e ele cai na B7: ' || r;
  assert (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000405d1') = 'nota b7', 'h) B7: clientes_interno gravado';
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1', $q$insert into public.clientes (nome) values (' PADARIA SOL') returning 'ok'$q$);
  assert r like 'ERRO:23505:%', 'h) B7: nome repetido na B7 continua 23505: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1',
    $q$insert into public.clientes (nome, agencia_id) values ('B7 para P', '00000000-0000-0000-0000-0000000405aa') returning 'ok'$q$);
  assert r like 'ERRO:42501:%', 'h) B7 não cria cliente em P: ' || r;
  -- sem sessão (postgres, service_role): mantém o valor recebido, padrão B7
  r := pg_temp.sem_sessao($q$insert into public.clientes (id, nome) values ('00000000-0000-0000-0000-0000000405d2', 'Sem sessão') returning agencia_id::text$q$);
  assert r = '00000000-0000-0000-0000-0000000000b7', 'sem sessão: padrão B7: ' || r;
  r := pg_temp.sem_sessao($q$insert into public.clientes (nome, agencia_id) values ('Sem sessão P', '00000000-0000-0000-0000-0000000405aa') returning agencia_id::text$q$);
  assert r = '00000000-0000-0000-0000-0000000405aa', 'sem sessão: agência explícita mantida: ' || r;
  -- quem passa por cima do RLS (aqui o postgres) com um uid na sessão também mantém o recebido
  perform set_config('teste.uid', '00000000-0000-0000-0000-0000000405a1', false);
  insert into clientes (id, nome, agencia_id) values ('00000000-0000-0000-0000-0000000405d3', 'Postgres com uid', '00000000-0000-0000-0000-0000000405aa');
  insert into clientes (id, nome) values ('00000000-0000-0000-0000-0000000405d4', 'Postgres com uid B7');
  perform set_config('teste.uid', '', false);
  assert (select agencia_id from clientes where id = '00000000-0000-0000-0000-0000000405d3') = '00000000-0000-0000-0000-0000000405aa'
     and (select agencia_id from clientes where id = '00000000-0000-0000-0000-0000000405d4') = '00000000-0000-0000-0000-0000000000b7',
    'postgres com uid: o recebido, padrão B7';
end $$;

-- ===== exclusão do próprio cliente pela parceira (a auditoria geral é da B7) =====
do $$
declare r text;
begin
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$with x as (delete from public.clientes where id = '00000000-0000-0000-0000-0000000405c2' returning 1) select count(*)::text from x$q$);
  assert r = '1', 'parceira exclui o próprio cliente: ' || r;
  assert not exists (select 1 from auditoria where alvo_id = '00000000-0000-0000-0000-0000000405c2'), 'exclusão da parceira não vai para a auditoria da B7';
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1',
    $q$with x as (delete from public.clientes where id = '00000000-0000-0000-0000-0000000405cb' returning 1) select count(*)::text from x$q$);
  assert r = '0' and exists (select 1 from clientes where id = '00000000-0000-0000-0000-0000000405cb'), 'parceira não exclui cliente da B7: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1',
    $q$with x as (delete from public.clientes where id = '00000000-0000-0000-0000-0000000405d1' returning 1) select count(*)::text from x$q$);
  assert r = '1' and exists (select 1 from auditoria where alvo_id = '00000000-0000-0000-0000-0000000405d1'), 'B7: exclusão auditada como antes: ' || r;
end $$;

-- ===== e) sem o módulo clientes: tudo do mapa fechado (o portal continua livre) =====
update agencias set modulos = '{}' where id = '00000000-0000-0000-0000-0000000405aa';
do $$
declare r text;
begin
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select count(*)::text from public.clientes$q$);
  assert r = '0', 'e) parceira sem o módulo não lê clientes: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select count(*)::text from public.clientes_resumo$q$);
  assert r = '0', 'e) nem clientes_resumo: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select count(*)::text from public.produtos$q$);
  assert r = '0', 'e) nem produtos: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$insert into public.clientes (nome) values ('Sem módulo') returning 'ok'$q$);
  assert r like 'ERRO:42501:%', 'e) nem cria cliente: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b1', $q$select count(*)::text from storage.objects where bucket_id = 'client-logos'$q$);
  assert r = '0', 'e) nem lê logos: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405b3', $q$select count(*)::text from public.produtos where client_id = '00000000-0000-0000-0000-0000000405c1'$q$);
  assert r = '1', 'e) portal da parceira continua livre na camada: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000405a1', $q$select count(*)::text from public.produtos where client_id = '00000000-0000-0000-0000-0000000405cb'$q$);
  assert r = '1', 'e) B7 igual: ' || r;
end $$;
update agencias set modulos = '{clientes}' where id = '00000000-0000-0000-0000-0000000405aa';

-- ===== idempotente e a verificação fica verde =====
\i supabase/sql/zzz405_agencias_clientes.sql
do $$
declare v jsonb;
begin
  assert (select count(*) from regexp_matches(pg_get_functiondef('public._clientes_separar_interno()'::regprocedure), 'zzz405', 'g')) = 1,
    'reaplicada: uma guarda só';
  assert (select count(*) from pg_trigger where tgrelid = 'public.clientes'::regclass and tgname = 'zz_auditar_cliente'
           and pg_get_triggerdef(oid) like '%agencia_id%') = 1, 'reaplicada: auditoria com o WHEN';
  assert (select count(*) from pg_trigger where tgrelid = 'public.clientes'::regclass and tgname = 'zz_trava_exclusao_cliente'
           and pg_get_triggerdef(oid) like '%WHEN ((old.agencia_id = %b7''::uuid))%') = 1, 'reaplicada: trava de exclusão com o WHEN B7';
  perform set_config('teste.uid', '', false);
  v := public.agencias_verificar();
  assert (v ->> 'ok')::boolean and not v ? 'erro', 'agencias_verificar: ' || v::text;
  assert (v ->> 'parceira_exclui_cliente')::boolean and v ->> 'parceira_exclui_cliente_sqlstate' is null,
    'agencias_verificar: a parceira exclui o próprio cliente: ' || v::text;
end $$;

-- a verificação acusa: exclusão de cliente pela parceira recusada (só o SQLSTATE) e view de dono sem o termo do módulo
create function pg_temp.trava() returns trigger language plpgsql as $$
begin
  if public.sou_parceira() then raise exception 'travado' using errcode = 'P0001'; end if;
  return old;
end $$;
create trigger zz_teste_trava before delete on public.clientes for each row execute function pg_temp.trava();
create view public.zz_v_sem_modulo as select * from (select client_id from public.produtos) agencias_d
 where '/* agencias */'::text is not null and '/* agencias dono */'::text is not null;
do $$
declare v jsonb;
begin
  perform set_config('teste.uid', '', false);
  v := public.agencias_verificar();
  assert v ? 'erro' and (v -> 'erro')::text like '%parceira_exclui_cliente (SQLSTATE P0001: travado%'
     and (v ->> 'parceira_exclui_cliente')::boolean = false and v ->> 'parceira_exclui_cliente_sqlstate' = 'P0001'
     and v ->> 'parceira_exclui_cliente_detalhe' like 'travado%',
    'verificação: exclusão recusada vira erro com o SQLSTATE e a 1ª linha: ' || v::text;
  assert (v -> 'erro')::text like '%zz_v_sem_modulo (view de dono com cliente sem o termo do módulo)%', 'verificação: view sem o termo: ' || v::text;
end $$;

-- sem o cliente da P_VERIF (criação falha) a prova da exclusão não roda: erro e false, nunca nulo
drop trigger zz_teste_trava on public.clientes;
drop view public.zz_v_sem_modulo;
create function pg_temp.sem_verif() returns trigger language plpgsql as $$
begin
  if new.nome like 'zzverif-%' then raise exception 'sem verif' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger zz_teste_sem_verif before insert on public.clientes for each row execute function pg_temp.sem_verif();
do $$
declare v jsonb;
begin
  perform set_config('teste.uid', '', false);
  v := public.agencias_verificar();
  assert v ? 'erro' and (v -> 'erro')::text like '%parceira_exclui_cliente (não rodou: P_VERIF não criada)%'
     and (v ->> 'parceira_exclui_cliente')::boolean = false,
    'verificação: prova da exclusão que não rodou é erro: ' || v::text;
end $$;

rollback;
