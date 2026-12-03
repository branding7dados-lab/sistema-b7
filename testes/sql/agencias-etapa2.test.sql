-- Asserções da zzz402 (etapa 2: cadastro da agência, módulos por agência, inicialização da parceira)
-- Roda DEPOIS dos testes da etapa 1 (o agencias.sh aplica a zzz402 pelo aplicador e só então roda agencias-etapa2*).
-- Tudo numa transação desfeita no fim: não deixa dado para os testes seguintes.
\set ON_ERROR_STOP 1
begin;

create or replace function pg_temp.sou(p uuid) returns void language sql as $$ select set_config('teste.uid', coalesce(p::text, ''), false) $$;
-- chama p_sql como p_uid (authenticated); devolve o resultado em texto ou 'ERRO:<sqlstate>'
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
create or replace function pg_temp.recusa(p_uid uuid, p_sql text, p_como text) returns void language plpgsql as $$
declare r text := pg_temp.chamar(p_uid, p_sql);
begin
  if r not like 'ERRO:%' then raise exception 'deveria ter recusado: % (veio %)', p_sql, r; end if;
  if p_como = '42501' and r not like 'ERRO:42501:%' then raise exception 'esperava 42501 em: % (veio %)', p_sql, r; end if;
  if p_como <> '42501' and position(p_como in r) = 0 then raise exception 'esperava "%" em: % (veio %)', p_como, p_sql, r; end if;
end $$;
create or replace function pg_temp.passa(p_uid uuid, p_sql text) returns text language plpgsql as $$
declare r text := pg_temp.chamar(p_uid, p_sql);
begin
  if r like 'ERRO:%' then raise exception 'não devia falhar: % (veio %)', p_sql, r; end if;
  return r;
end $$;
create or replace function pg_temp.guardada(f regprocedure) returns boolean language sql as $$
  select case when l.lanname = 'plpgsql'
              then position(E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n' in p.prosrc) > 0
              when l.lanname = 'sql' then left(p.prosrc, 51) = E'select public.exige_nao_parceira(); /* agencias */\n'
              else false end
    from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = f
$$;
-- "antes" (as _base, cópia exata da definição anterior à zzz402) e "depois" (os nomes de sempre + minha_sessao)
create or replace function pg_temp.foto_base(u uuid) returns jsonb language plpgsql as $$
begin
  perform set_config('teste.uid', coalesce(u::text, ''), false);
  return jsonb_build_object(
    'me', to_jsonb(public._modulos_efetivos_base(u)), 'mn', public._modulos_niveis_base(u),
    'ta', (select jsonb_agg(public._tem_acesso_modulo_base(m.id) order by m.ordem, m.id) from public.modulos m),
    'nv', (select jsonb_agg(public._nivel_modulo_base(m.id, u) order by m.ordem, m.id) from public.modulos m),
    'nv1', (select jsonb_agg(public._nivel_modulo_base(m.id) order by m.ordem, m.id) from public.modulos m));
end $$;
create or replace function pg_temp.foto(u uuid) returns jsonb language plpgsql as $$
declare r jsonb; ms text[] := array(select m.id from public.modulos m order by m.ordem, m.id);  -- lido como postgres
begin
  perform set_config('teste.uid', coalesce(u::text, ''), false);
  set role authenticated;
  r := jsonb_build_object(
    'me', to_jsonb(public.modulos_efetivos(u)), 'mn', public.modulos_niveis(u),
    'ta', (select jsonb_agg(public.tem_acesso_modulo(m) order by o) from unnest(ms) with ordinality x(m, o)),
    'nv', (select jsonb_agg(public.nivel_modulo(m, u) order by o) from unnest(ms) with ordinality x(m, o)),
    'nv1', (select jsonb_agg(public.nivel_modulo(m) order by o) from unnest(ms) with ordinality x(m, o)),
    's_me', (select to_jsonb(s.modulos) from public.minha_sessao s),
    's_mn', (select s.niveis from public.minha_sessao s));
  reset role;
  return r;
end $$;

-- ===== cenário =====
-- IDs: AB admin B7 · CO coordenador · DE designer · VI videomaker · PO portal · PA admin da parceira (criada no teste)
insert into modulos (id, ordem, rotulo)
select m, o::int, m from unnest(array['clientes', 'linhas', 'roteiros', 'gravacoes', 'video', 'legendas', 'design', 'publicacoes',
  'aprovacoes', 'semanas', 'kanban', 'calendario', 'oportunidades', 'whatsapp', 'lixeira', 'equipe', 'operacoes', 'site'])
  with ordinality u(m, o)
 where not exists (select 1 from modulos x where x.id = u.m);
insert into funcao_modulos (funcao, modulo, nivel) values
  ('coordenador', 'clientes', 'total'), ('coordenador', 'video', 'total'), ('coordenador', 'kanban', 'editar'),
  ('designer', 'design', 'editar'), ('designer', 'linhas', 'ver'),
  ('videomaker', 'video', 'total'), ('videomaker', 'gravacoes', 'editar');
insert into perfis (id, nome, username, papel, eh_admin, funcao) values
  ('00000000-0000-0000-0000-0000000402a1', 'Admin B7 e2', 'e2_ab', 'admin', true, null),
  ('00000000-0000-0000-0000-0000000402a2', 'Coord e2', 'e2_co', 'coordenador', false, 'coordenador'),
  ('00000000-0000-0000-0000-0000000402a3', 'Design e2', 'e2_de', 'designer', false, 'designer'),
  ('00000000-0000-0000-0000-0000000402a4', 'Video e2', 'e2_vi', 'videomaker', false, 'videomaker'),
  ('00000000-0000-0000-0000-0000000402c1', 'Portal e2', 'e2_po', 'cliente', false, null);
insert into perfil_modulos (perfil_id, modulo, efeito, nivel) values
  ('00000000-0000-0000-0000-0000000402a3', 'calendario', 'permitir', 'ver'),
  ('00000000-0000-0000-0000-0000000402a3', 'linhas', 'negar', null);

-- ===== 1) catálogo: _base = cópia exata, o nome de sempre vira embrulho com o MESMO OID =====
do $$
declare r record; b regprocedure; w regprocedure;
begin
  assert (select count(*) from teste.funcoes_antes where nome in ('modulos_efetivos', 'tem_acesso_modulo', 'nivel_modulo', 'modulos_niveis')) = 4,
    'snapshot das 4 funções';
  for r in select * from teste.funcoes_antes where nome in ('modulos_efetivos', 'tem_acesso_modulo', 'nivel_modulo', 'modulos_niveis') loop
    w := to_regprocedure(r.sig);
    b := to_regprocedure(regexp_replace(r.sig, '^(public\.)?' || r.nome || '\(', 'public._' || r.nome || '_base('));
    assert w is not null and w::oid = r.oid, format('%s: mesmo OID', r.nome);
    assert b is not null, format('%s: _base existe', r.nome);
    assert (select prosrc from pg_proc where oid = b) = r.prosrc, format('%s: _base é cópia exata', r.nome);
    assert (select proconfig::text from pg_proc where oid = b) is not distinct from r.config, format('%s: _base mesmo SET', r.nome);
    assert (select (provolatile, prosecdef) from pg_proc where oid = b) = (r.provolatile, r.prosecdef), format('%s: _base mesma volatilidade/segurança', r.nome);
    assert pg_get_function_arguments(b) = r.args, format('%s: _base mesmos argumentos', r.nome);
    assert not has_function_privilege('authenticated', b, 'execute') and not has_function_privilege('anon', b, 'execute'),
      format('%s: _base sem execute para authenticated/anon', r.nome);
    assert (select proconfig::text from pg_proc where oid = w) is not distinct from r.config, format('%s: embrulho mesmo SET', r.nome);
    assert (select (provolatile, prosecdef) from pg_proc where oid = w) = (r.provolatile, r.prosecdef), format('%s: embrulho mesma volatilidade/segurança', r.nome);
    assert pg_get_function_arguments(w) = r.args and pg_get_function_result(w) = r.resultado, format('%s: embrulho mesma assinatura', r.nome);
    assert position('_' || r.nome || '_base(' in (select prosrc from pg_proc where oid = w)) > 0, format('%s: embrulho chama a _base', r.nome);
    assert position('/* agencias */' in (select prosrc from pg_proc where oid = w)) = 0, format('%s: embrulho sem guarda', r.nome);
    assert has_function_privilege('authenticated', w, 'execute'), format('%s: authenticated executa o embrulho', r.nome);
  end loop;
end $$;

-- ===== 2) B7: resultado idêntico ao de antes, para admin, coordenador, designer, videomaker e portal =====
do $$
declare u uuid; a jsonb; d jsonb;
begin
  foreach u in array array['00000000-0000-0000-0000-0000000402a1', '00000000-0000-0000-0000-0000000402a2', '00000000-0000-0000-0000-0000000402a3',
                           '00000000-0000-0000-0000-0000000402a4', '00000000-0000-0000-0000-0000000402c1']::uuid[] loop
    a := pg_temp.foto_base(u);
    d := pg_temp.foto(u);
    assert (d - 's_me' - 's_mn') = a, format('B7 %s: antes %s, depois %s', u, a, d);
    assert d -> 's_me' = a -> 'me' and d -> 's_mn' = a -> 'mn', format('B7 %s: minha_sessao igual (%s)', u, d);
  end loop;
  -- o teste não é vazio: cada perfil tem o que se espera
  a := pg_temp.foto_base('00000000-0000-0000-0000-0000000402a1');
  assert (a -> 'me') @> to_jsonb(array['clientes', 'linhas', 'roteiros', 'gravacoes', 'video', 'legendas', 'design', 'publicacoes',
           'aprovacoes', 'semanas', 'kanban', 'calendario', 'oportunidades', 'whatsapp', 'lixeira', 'equipe', 'operacoes', 'site'])
     and (a -> 'mn' ->> 'whatsapp')::int = 3, 'admin B7: os 18 módulos, total: ' || a::text;
  a := pg_temp.foto_base('00000000-0000-0000-0000-0000000402a2');
  assert a -> 'me' = '["clientes", "video", "kanban"]' and (a -> 'mn' ->> 'kanban')::int = 2, 'coordenador: módulos e nível';
  a := pg_temp.foto_base('00000000-0000-0000-0000-0000000402a3');
  assert a -> 'me' = '["design", "calendario"]' and (a -> 'mn' ->> 'calendario')::int = 1, 'designer: exceções da pessoa';
  a := pg_temp.foto_base('00000000-0000-0000-0000-0000000402a4');
  assert a -> 'me' = '["gravacoes", "video"]' or a -> 'me' = '["video", "gravacoes"]', 'videomaker: módulos';
  a := pg_temp.foto_base('00000000-0000-0000-0000-0000000402c1');
  assert a -> 'me' = '[]' and a -> 'mn' = '{}', 'portal: nada';
end $$;

-- ===== 3) agencias_listar / agencia_salvar: só administrador pleno da B7 =====
select set_config('teste.e2', pg_temp.passa('00000000-0000-0000-0000-0000000402a1',
  $$select public.agencia_salvar(null, '  Parceira E2  ', '{}', '{}', true)::text$$), false);
insert into perfis (id, nome, username, papel, eh_admin, agencia_id) values
  ('00000000-0000-0000-0000-0000000402b1', 'Admin E2', 'e2_pa', 'admin', true, current_setting('teste.e2')::uuid);
insert into clientes (id, nome, agencia_id) values ('00000000-0000-0000-0000-000000402cb1', 'Cliente E2', current_setting('teste.e2')::uuid);
insert into conteudos (client_id) values ('00000000-0000-0000-0000-000000402cb1');

do $$
declare r text;
begin
  r := pg_temp.passa('00000000-0000-0000-0000-0000000402a1',
    format($q$select jsonb_agg(to_jsonb(l) - 'criada_em') from public.agencias_listar() l where l.id = %L$q$, current_setting('teste.e2')));
  assert r::jsonb = jsonb_build_array(jsonb_build_object('id', current_setting('teste.e2'), 'nome', 'Parceira E2', 'ativa', true,
    'modulos', '[]'::jsonb, 'recursos', '{}'::jsonb, 'usuarios', 1, 'clientes', 1, 'conteudos', 1)), 'listar: a parceira com contagens: ' || r::text;
  r := pg_temp.passa('00000000-0000-0000-0000-0000000402a1',
    $q$select count(*)::text from public.agencias_listar() l where l.id = '00000000-0000-0000-0000-0000000000b7'$q$);
  assert r = '0', 'listar não traz a B7';
end $$;
select pg_temp.recusa('00000000-0000-0000-0000-0000000402b1', $$select count(*)::text from public.agencias_listar()$$, '42501');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402a2', $$select count(*)::text from public.agencias_listar()$$, '42501');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402c1', $$select count(*)::text from public.agencias_listar()$$, '42501');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402b1', $$select public.agencia_salvar(null, 'X', '{}', '{}', true)::text$$, '42501');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402a2', $$select public.agencia_salvar(null, 'X', '{}', '{}', true)::text$$, '42501');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402c1', $$select public.agencia_salvar(null, 'X', '{}', '{}', true)::text$$, '42501');
select pg_temp.recusa(null, $$select count(*)::text from public.agencias_listar()$$, '42501');
-- recusas de conteúdo
select pg_temp.recusa('00000000-0000-0000-0000-0000000402a1',
  $$select public.agencia_salvar('00000000-0000-0000-0000-0000000000b7', 'B7', '{}', '{}', true)::text$$, 'B7');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402a1',
  $$select public.agencia_salvar(null, 'X', array['clientes', 'naoexiste'], '{}', true)::text$$, 'Módulo desconhecido');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402a1', $$select public.agencia_salvar(null, '   ', '{}', '{}', true)::text$$, '80');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402a1',
  $$select public.agencia_salvar(null, repeat('a', 81), '{}', '{}', true)::text$$, '80');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402a1',
  $$select public.agencia_salvar('00000000-0000-0000-0000-00000000dead', 'X', '{}', '{}', true)::text$$, 'não encontrada');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402a1', $$select public.agencia_salvar(null, 'X', '{}', '[1]', true)::text$$, 'Recursos');

-- ===== 4) minha_agencia_info e módulos da parceira (antes e depois de liberar 'clientes') =====
do $$
declare r jsonb; e text := current_setting('teste.e2');
begin
  r := pg_temp.passa('00000000-0000-0000-0000-0000000402a1', 'select public.minha_agencia_info()::text')::jsonb;
  assert r ->> 'id' = '00000000-0000-0000-0000-0000000000b7' and r ->> 'nome' = 'B7' and not (r ->> 'parceira')::boolean
     and jsonb_array_length(r -> 'modulos') = 18 and (r ->> 'ativa')::boolean and r ? 'recursos', 'info B7: ' || r::text;
  r := pg_temp.passa('00000000-0000-0000-0000-0000000402b1', 'select public.minha_agencia_info()::text')::jsonb;
  assert r = jsonb_build_object('id', e, 'nome', 'Parceira E2', 'parceira', true, 'modulos', '[]'::jsonb, 'recursos', '{}'::jsonb, 'ativa', true),
    'info parceira: ' || r::text;

  r := pg_temp.foto('00000000-0000-0000-0000-0000000402b1');
  assert r -> 'me' = '[]' and r -> 'mn' = '{}' and r -> 's_me' = '[]' and r -> 's_mn' = '{}', 'parceira sem módulos: ' || r::text;
  assert not exists (select 1 from jsonb_array_elements(r -> 'ta') x where x = 'true'), 'parceira sem módulos: tem_acesso_modulo falso';
  assert not exists (select 1 from jsonb_array_elements(r -> 'nv') x where x <> '0'), 'parceira sem módulos: nível 0';
  assert not exists (select 1 from jsonb_array_elements(r -> 'nv1') x where x <> '0'), 'parceira sem módulos: nível 0 (sem p_id)';
  -- a base continua vendo tudo (o filtro é do embrulho)
  assert jsonb_array_length(pg_temp.foto_base('00000000-0000-0000-0000-0000000402b1') -> 'me') >= 18, 'base da parceira: todos';

  perform pg_temp.passa('00000000-0000-0000-0000-0000000402a1',
    format($q$select public.agencia_salvar(%L, 'Parceira E2', array['clientes', 'clientes'], '{"ia": true}', true)::text$q$, e));
  r := pg_temp.foto('00000000-0000-0000-0000-0000000402b1');
  assert r -> 'me' = '["clientes"]' and r -> 's_me' = '["clientes"]', 'parceira com clientes: modulos ' || r::text;
  assert r -> 'mn' = '{"clientes": 3}' and r -> 's_mn' = '{"clientes": 3}', 'parceira com clientes: niveis ' || r::text;
  assert (select count(*) from jsonb_array_elements(r -> 'ta') x where x = 'true') = 1, 'tem_acesso_modulo só clientes';
  assert (select count(*) from jsonb_array_elements(r -> 'nv') x where x <> '0') = 1, 'nivel_modulo só clientes';
  assert pg_temp.passa('00000000-0000-0000-0000-0000000402b1', $q$select public.tem_acesso_modulo('clientes')::text$q$) = 'true'
     and pg_temp.passa('00000000-0000-0000-0000-0000000402b1', $q$select public.tem_acesso_modulo('video')::text$q$) = 'false', 'tem_acesso_modulo';
  assert pg_temp.passa('00000000-0000-0000-0000-0000000402b1', $q$select public.nivel_modulo('clientes')::text$q$) = '3'
     and pg_temp.passa('00000000-0000-0000-0000-0000000402b1', $q$select public.nivel_modulo('video')::text$q$) = '0', 'nivel_modulo';
  r := pg_temp.passa('00000000-0000-0000-0000-0000000402b1', 'select public.minha_agencia_info()::text')::jsonb;
  assert r -> 'modulos' = '["clientes"]' and r -> 'recursos' = '{"ia": true}', 'info parceira atualizada: ' || r::text;
  -- B7 consultando o perfil da parceira: só os módulos da agência dela
  assert pg_temp.passa('00000000-0000-0000-0000-0000000402a1',
    $q$select public.modulos_efetivos('00000000-0000-0000-0000-0000000402b1')::text$q$) = '{clientes}', 'B7 vê módulos da parceira filtrados';
end $$;

-- ===== 5) sistema_config: a parceira lê só as chaves liberadas e não escreve =====
delete from sistema_config where chave in ('aparencia', 'modulos_desligados', 'limites_admin', 'recado', 'textos', 'novidades');
insert into sistema_config (chave, valor) values ('aparencia', '{"p": "b7"}'), ('modulos_desligados', '{}'),
  ('limites_admin', '{"x": 1}'), ('recado', '"oi"'), ('textos', '{"portal_a": "A", "b": "B"}'),
  ('novidades', '[{"id": "b7-interna", "titulo": "texto interno da B7"}]');
-- permissiva provisória de escrita: prova que é a camada (e não a falta de permissiva) que fecha a escrita da parceira
create policy zz_e2_escreve on sistema_config for all to authenticated using (true) with check (true);
do $$
declare r text;
begin
  r := pg_temp.passa('00000000-0000-0000-0000-0000000402b1', $q$select string_agg(chave, ',' order by chave) from public.sistema_config$q$);
  assert r = 'aparencia,modulos_desligados', 'parceira lê só as liberadas: ' || r::text;
  -- novidades da B7 (texto interno) ficam fechadas para a parceira (spec §5)
  r := pg_temp.passa('00000000-0000-0000-0000-0000000402b1',
    $q$select count(*)::text from public.sistema_config where chave = 'novidades'$q$);
  assert r = '0', 'parceira não lê novidades da B7: ' || r::text;
  assert pg_temp.passa('00000000-0000-0000-0000-0000000402a1',
    $q$select count(*)::text from public.sistema_config where chave = 'novidades'$q$) = '1', 'B7 lê novidades';
  r := pg_temp.passa('00000000-0000-0000-0000-0000000402a1',
    $q$select string_agg(chave, ',' order by chave) from public.sistema_config where chave in ('aparencia','limites_admin','recado')$q$);
  assert r = 'aparencia,limites_admin,recado', 'B7 lê tudo: ' || r::text;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000402b1',
    $q$with x as (delete from public.sistema_config where chave = 'aparencia' returning 1) select count(*)::text from x$q$);
  assert r = '0', 'parceira não apaga: ' || r::text;
end $$;
select pg_temp.recusa('00000000-0000-0000-0000-0000000402b1',
  $$with x as (update public.sistema_config set valor = '{}' where chave = 'aparencia' returning 1) select count(*)::text from x$$, '42501');
select pg_temp.recusa('00000000-0000-0000-0000-0000000402b1',
  $$with x as (insert into public.sistema_config (chave, valor) values ('aparencia2', '{}') returning 1) select count(*)::text from x$$, '42501');
do $$ begin
  assert (select valor from sistema_config where chave = 'aparencia') = '{"p": "b7"}', 'aparencia intacta';
  assert pg_temp.passa('00000000-0000-0000-0000-0000000402a1',
    $q$with x as (update public.sistema_config set valor = valor where chave = 'recado' returning 1) select count(*)::text from x$q$) = '1',
    'B7 continua escrevendo';
end $$;
drop policy zz_e2_escreve on sistema_config;

-- ===== 6) inicialização: sistema_avisos, textos_padrao e minhas_acoes =====
do $$
declare r record; s text;
begin
  -- sem dado de cliente: a guarda saiu (corpo igual ao de antes da zzz399) e a função foi registrada
  for r in select * from teste.funcoes_antes where nome in ('sistema_avisos', 'textos_padrao') loop
    assert not pg_temp.guardada(r.oid::regprocedure), format('%s: sem guarda', r.nome);
    assert (select prosrc from pg_proc where oid = r.oid) = r.prosrc, format('%s: corpo igual ao de antes', r.nome);
    assert (select motivo from agencias_funcoes_sem_guarda where to_regprocedure(assinatura) = r.oid) = 'inicialização: sem dado de cliente (zzz402)',
      format('%s: registrada em agencias_funcoes_sem_guarda', r.nome);
  end loop;
  -- minhas_acoes já estava fora da guarda (é chamada por minha_sessao): nada muda, nada registrado
  select * into r from teste.funcoes_antes where nome = 'minhas_acoes';
  assert (select prosrc from pg_proc where oid = r.oid) = r.prosrc and not pg_temp.guardada(r.oid::regprocedure), 'minhas_acoes intocada';
  assert not exists (select 1 from agencias_funcoes_sem_guarda where to_regprocedure(assinatura) = r.oid), 'minhas_acoes não registrada';
  -- funcionam para a parceira
  s := pg_temp.passa('00000000-0000-0000-0000-0000000402b1', 'select public.sistema_avisos()::text');
  assert s::jsonb -> 'aparencia' = '{"p": "b7"}', 'sistema_avisos da parceira: ' || s;
  s := pg_temp.passa('00000000-0000-0000-0000-0000000402b1', 'select public.textos_padrao()::text');
  assert s::jsonb ? 'portal_a', 'textos_padrao da parceira: ' || s;
  perform pg_temp.passa('00000000-0000-0000-0000-0000000402b1', 'select public.minhas_acoes()::text');
  -- e para a B7, como antes
  perform pg_temp.passa('00000000-0000-0000-0000-0000000402a1', 'select public.sistema_avisos()::text');
  assert pg_temp.passa('00000000-0000-0000-0000-0000000402a1', 'select public.textos_padrao()::text')::jsonb = '{"portal_a": "A", "b": "B"}',
    'textos_padrao da B7';
end $$;

-- ===== 7) perfil novo em agência inativa é recusado =====
select set_config('teste.e2i', pg_temp.passa('00000000-0000-0000-0000-0000000402a1',
  $$select public.agencia_salvar(null, 'Inativa E2', '{}', '{}', false)::text$$), false);
do $$
begin
  begin
    insert into perfis (id, nome, username, papel, agencia_id)
    values ('00000000-0000-0000-0000-0000000402b9', 'Novo', 'e2_novo', 'admin', current_setting('teste.e2i')::uuid);
    raise exception 'perfil em agência inativa devia ser recusado';
  exception when others then
    if position('inativa' in sqlerrm) = 0 then raise; end if;
  end;
end $$;

-- ===== 8) RPCs novas: guarda, grants e a lista de sem-guarda =====
do $$ begin
  assert pg_temp.guardada('public.agencias_listar()'), 'agencias_listar com guarda';
  assert pg_temp.guardada('public.agencia_salvar(uuid, text, text[], jsonb, boolean)'), 'agencia_salvar com guarda';
  assert (select motivo from agencias_funcoes_sem_guarda where assinatura = 'public.minha_agencia_info()') = 'só a própria agência',
    'minha_agencia_info na lista';
  assert has_function_privilege('authenticated', 'public.agencias_listar()', 'execute')
     and has_function_privilege('authenticated', 'public.agencia_salvar(uuid, text, text[], jsonb, boolean)', 'execute')
     and has_function_privilege('authenticated', 'public.minha_agencia_info()', 'execute'), 'authenticated executa as RPCs';
  assert not has_function_privilege('anon', 'public.agencias_listar()', 'execute')
     and not has_function_privilege('anon', 'public.agencia_salvar(uuid, text, text[], jsonb, boolean)', 'execute')
     and not has_function_privilege('anon', 'public.minha_agencia_info()', 'execute'), 'anon não executa as RPCs';
  assert not has_function_privilege('authenticated', 'public.agencias_exigir_isolamento()', 'execute')
     and not has_function_privilege('anon', 'public.agencias_exigir_isolamento()', 'execute')
     and not has_function_privilege('service_role', 'public.agencias_exigir_isolamento()', 'execute'), 'exigir_isolamento só do dono';
  assert not (select prosecdef from pg_proc where oid = 'public.agencias_exigir_isolamento()'::regprocedure), 'exigir_isolamento é invoker';
end $$;

-- ===== 9) rodar de novo (idempotente) e o ramo "lê tabela de cliente: fica com a guarda" =====
delete from agencias_funcoes_sem_guarda where assinatura = 'public.textos_padrao()';
create or replace function public.textos_padrao() returns jsonb language sql stable security definer set search_path = public
as $$select public.exige_nao_parceira(); /* agencias */
select to_jsonb((select count(*) from public.clientes))$$;
\i supabase/sql/zzz402_agencias_etapa2.sql
do $$
declare r record;
begin
  assert pg_temp.guardada('public.textos_padrao()'), 'textos_padrao que lê clientes fica com a guarda';
  assert not exists (select 1 from agencias_funcoes_sem_guarda where assinatura = 'public.textos_padrao()'), 'e não entra na lista';
  for r in select * from teste.funcoes_antes where nome in ('modulos_efetivos', 'tem_acesso_modulo', 'nivel_modulo', 'modulos_niveis') loop
    assert (select prosrc from pg_proc where oid = to_regprocedure(regexp_replace(r.sig, '^(public\.)?' || r.nome || '\(', 'public._' || r.nome || '_base(')))
           = r.prosrc, format('%s: _base não foi copiada de novo', r.nome);
  end loop;
  select * into r from teste.funcoes_antes where nome = 'sistema_avisos';
  assert not pg_temp.guardada(r.oid::regprocedure) and (select prosrc from pg_proc where oid = r.oid) = r.prosrc, 'sistema_avisos segue sem guarda';
end $$;
select pg_temp.recusa('00000000-0000-0000-0000-0000000402b1', 'select public.textos_padrao()::text', '42501');
-- lista de permissão (falha fechado): também fica com a guarda quem lê tabela só-da-B7 sem coluna de cliente,
-- chama outra função de public ou usa execute; e sai a de quem só lê sistema_config com ajudantes de papel
create function public.zz_e2_definer() returns int language sql stable security definer set search_path = public as $$ select 1 $$;
grant execute on function public.zz_e2_definer() to authenticated;
insert into agencias_funcoes_sem_guarda (assinatura, motivo) values ('public.zz_e2_definer()', 'teste');
delete from agencias_funcoes_sem_guarda where assinatura = 'public.textos_padrao()';
create or replace function public.textos_padrao() returns jsonb language sql stable security definer set search_path = public
as $$select public.exige_nao_parceira(); /* agencias */
select to_jsonb((select count(*) from public.modulos))$$;
\i supabase/sql/zzz402_agencias_etapa2.sql
do $$ begin
  assert pg_temp.guardada('public.textos_padrao()'), 'lê tabela sem coluna de cliente (modulos): fica com a guarda';
  assert not exists (select 1 from agencias_funcoes_sem_guarda where assinatura = 'public.textos_padrao()'), 'modulos: fora da lista';
end $$;
create or replace function public.textos_padrao() returns jsonb language sql stable security definer set search_path = public
as $$select public.exige_nao_parceira(); /* agencias */
select to_jsonb(public.zz_e2_definer())$$;
\i supabase/sql/zzz402_agencias_etapa2.sql
do $$ begin
  assert pg_temp.guardada('public.textos_padrao()'), 'chama outra função de public: fica com a guarda';
  assert not exists (select 1 from agencias_funcoes_sem_guarda where assinatura = 'public.textos_padrao()'), 'função: fora da lista';
end $$;
drop function public.textos_padrao();
create function public.textos_padrao() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  execute 'select ''{}''::jsonb';
  return '{}'::jsonb;
end $$;
grant execute on function public.textos_padrao() to authenticated;
\i supabase/sql/zzz402_agencias_etapa2.sql
do $$ begin
  assert pg_temp.guardada('public.textos_padrao()'), 'execute: fica com a guarda';
  assert not exists (select 1 from agencias_funcoes_sem_guarda where assinatura = 'public.textos_padrao()'), 'execute: fora da lista';
end $$;
create or replace function public.textos_padrao() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  return case when public.sou_admin() and public.sessao_valida()
              then (select c.valor from public.sistema_config c where c.chave = 'textos') else now()::text::jsonb end;
end $$;
\i supabase/sql/zzz402_agencias_etapa2.sql
do $$ begin
  assert not pg_temp.guardada('public.textos_padrao()'), 'só sistema_config + ajudantes (plpgsql): guarda tirada';
  assert position('/* agencias */' in (select prosrc from pg_proc where oid = 'public.textos_padrao()'::regprocedure)) = 0, 'sem marcador';
  assert (select motivo from agencias_funcoes_sem_guarda where assinatura = 'public.textos_padrao()') = 'inicialização: sem dado de cliente (zzz402)',
    'plpgsql: registrada';
end $$;
do $$ begin
  assert pg_temp.foto('00000000-0000-0000-0000-0000000402b1') -> 'me' = '["clientes"]', 'reaplicada: parceira segue com clientes';
  assert pg_temp.foto('00000000-0000-0000-0000-0000000402a2') - 's_me' - 's_mn' = pg_temp.foto_base('00000000-0000-0000-0000-0000000402a2'),
    'reaplicada: B7 igual';
end $$;

-- ===== 10) verificação de isolamento continua ok (com a parceira, o cliente dela e as chaves liberadas no banco) =====
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert (v ->> 'ok')::boolean and not v ? 'erro', 'agencias_verificar: ' || v::text;
  perform public.agencias_exigir_isolamento();
end $$;
-- e exigir_isolamento falha quando há vazamento
create table public.zz_e2_vaza (n int);
do $$ begin
  begin
    perform public.agencias_exigir_isolamento();
    raise exception 'exigir_isolamento devia falhar';
  exception when others then
    if position('vazamento: ' in sqlerrm) = 0 or position('zz_e2_vaza' in sqlerrm) = 0 then raise; end if;
  end;
end $$;

rollback;
