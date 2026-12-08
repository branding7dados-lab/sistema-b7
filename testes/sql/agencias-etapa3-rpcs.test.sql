-- Asserções da zzz406 (etapa 3, tarefa 4: RPCs do cadastro e da Equipe do portal liberadas com filtro).
-- Roda DEPOIS da zzz402 em diante (o agencias.sh aplica as novas pelo aplicador e só então roda agencias-etapa[2-9]*).
-- No esboço essas funções são stubs (sql, sem security definer): a zzz406 as pula. Aqui elas são recriadas como estão no
-- banco real (plpgsql, security definer, a linha de guarda da zzz399 logo antes do BEGIN de topo, do agencias_dono da
-- zzz404; corpos de supabase/sql/zzz389_cadastro_cliente.sql, zzz391_n7_clientes.sql e migration_cliente_papeis.sql,
-- encurtados onde não importa) e a zzz406 é reaplicada (\i), como aconteceria no banco real.
-- Tudo numa transação desfeita no fim: não deixa dado para os testes seguintes.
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
create or replace function pg_temp.dono(f regprocedure) returns text language sql as $$
  select pg_get_userbyid(proowner)::text from pg_proc where oid = f
$$;
do $$ begin perform set_config('teste.uid', '', false); end $$;

-- ===== o banco real antes da zzz406 (o esboço não tem) =====
create temp table avisos (dest uuid, titulo text) on commit drop;
grant all on avisos to public;
-- _acesso_notificar (corpo só no banco real): anota o destinatário e grava a notificação, como no banco real (a sonda
-- da agencias_verificar(), zzz407, procura o aviso em notificacoes)
create or replace function public._acesso_notificar(p_dest uuid, p_tipo text, p_titulo text, p_msg text, p_link text, p_pedido uuid, p_dados jsonb)
returns void language sql as $$
  insert into pg_temp.avisos values (p_dest, p_titulo);
  insert into public.notificacoes (destinatario_id, evento_id, tipo, titulo, mensagem, link, dados)
  values (p_dest, gen_random_uuid(), p_tipo, p_titulo, p_msg, p_link, p_dados)
$$;

create or replace function public.cliente_cadastro(p_cliente uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare c public.clientes; r jsonb;
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  if not public._cadastro_pode_ler() then raise exception 'Só a equipe vê o cadastro do cliente.' using errcode = '42501'; end if;
  select * into c from public.clientes where id = p_cliente and deleted_at is null;
  if c.id is null then raise exception 'Cliente não encontrado.'; end if;
  r := jsonb_build_object(
    'cliente', jsonb_build_object('id', c.id, 'nome', c.nome),
    'interno', coalesce((select jsonb_build_object('cidade', coalesce(i.cidade, ''), 'n7_cliente_id', i.n7_cliente_id)
                 from public.clientes_interno i where i.client_id = c.id), jsonb_build_object('cidade', '', 'n7_cliente_id', null)),
    'equipe', (select jsonb_object_agg(f.funcao, (select jsonb_build_object('id', p.id, 'nome', p.nome)
                   from public.cliente_responsaveis cr join public.perfis p on p.id = cr.perfil_id
                  where cr.client_id = c.id and cr.funcao = f.funcao))
                 from (values ('coordenador'), ('designer'), ('videomaker')) f(funcao)),
    'pode_editar', public._cadastro_pode_editar());
  return r;
end $function$;

create or replace function public.cliente_cadastro_pessoas()
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  if not public._cadastro_pode_ler() then raise exception 'Só a equipe vê a lista.' using errcode = '42501'; end if;
  return (select jsonb_object_agg(f.funcao, (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'nome', p.nome) order by p.nome), '[]'::jsonb)
             from public.perfis p where public._cadastro_serve(p.id, f.funcao)))
            from (values ('coordenador'), ('designer'), ('videomaker')) f(funcao));
end $function$;

create or replace function public.cliente_cadastro_salvar(p_cliente uuid, p_dados jsonb)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare c public.clientes; d jsonb; t text; f text; pid uuid;
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  if not public._cadastro_pode_editar() then raise exception 'Seu acesso não deixa editar o cadastro do cliente.' using errcode = '42501'; end if;
  select * into c from public.clientes where id = p_cliente and deleted_at is null;
  if c.id is null then raise exception 'Cliente não encontrado.'; end if;
  if jsonb_typeof(p_dados) is distinct from 'object' then raise exception 'Dados inválidos.'; end if;

  -- 1) dados internos
  d := p_dados->'interno';
  if d is not null then
    if d ? 'n7_cliente_id' and nullif(trim(d->>'n7_cliente_id'), '') is not null then
      select cl.nome into t from public.clientes_interno ix join public.clientes cl on cl.id = ix.client_id
       where ix.n7_cliente_id = trim(d->>'n7_cliente_id') and ix.client_id <> c.id limit 1;
      if t is not null then raise exception 'Esse cliente do Núcleo 7 já está ligado a "%" no B7.', t; end if;
    end if;
    insert into public.clientes_interno (client_id) values (c.id) on conflict (client_id) do nothing;
    update public.clientes_interno i set
      n7_cliente_id = case when d ? 'n7_cliente_id' then nullif(trim(d->>'n7_cliente_id'), '') else i.n7_cliente_id end,
      cidade = case when d ? 'cidade' then nullif(trim(d->>'cidade'), '') else i.cidade end
     where i.client_id = c.id;
  end if;

  -- 1b) logo vinda do Núcleo 7: só entra quando o cliente está sem logo
  if coalesce(trim(p_dados->>'logo_n7'), '') <> '' then
    update public.clientes set logo_url = trim(p_dados->>'logo_n7') where id = c.id and coalesce(logo_url, '') = '';
  end if;

  -- 4) pacote: { pacote_id, ajuste (lista de itens ou null), desde }
  d := p_dados->'pacote';
  if d is not null then
    update public.clientes set pacote_id = case when d ? 'pacote_id' then nullif(d->>'pacote_id', '')::uuid else pacote_id end where id = c.id;
  end if;

  -- 5) equipe responsável: { coordenador: uuid|null, designer: …, videomaker: … }
  d := p_dados->'equipe';
  if d is not null then
    for f in select * from unnest(array['coordenador', 'designer', 'videomaker']) loop
      if d ? f then
        pid := nullif(d->>f, '')::uuid;
        if pid is null then
          delete from public.cliente_responsaveis where client_id = c.id and funcao = f;
        else
          if not public._cadastro_serve(pid, f) then raise exception 'Essa pessoa não pode ser responsável por essa função.'; end if;
          delete from public.cliente_responsaveis where client_id = c.id and funcao = f;
          insert into public.cliente_responsaveis (client_id, funcao, perfil_id) values (c.id, f, pid);
        end if;
      end if;
    end loop;
  end if;

  return public.cliente_cadastro(c.id);
end $function$;

create or replace function public.cliente_pessoas(p_client uuid)
 returns table(id uuid, nome text, username text, avatar_url text, papel text, estado text, ultimo_acesso timestamp with time zone, sou_eu boolean, senha_provisoria boolean)
 language plpgsql stable security definer set search_path to 'public'
as $function$
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  if not (public._posso_gerir_cliente(p_client) or public.sou_equipe()) then
    raise exception 'Só o dono da empresa vê a equipe.' using errcode = '42501';
  end if;
  return query
    select p.id, p.nome, p.username, p.avatar_url, pc.papel, p.estado, coalesce(p.last_seen_at, p.last_login_at), p.id = auth.uid(), p.senha_provisoria
      from public.perfil_clientes pc join public.perfis p on p.id = pc.perfil_id
     where pc.client_id = p_client and p.papel = 'cliente' and p.estado <> 'removida'
     order by case pc.papel when 'dono' then 0 when 'gestor' then 1 else 2 end, p.nome;
end $function$;

create or replace function public._cliente_avisar_b7(p_client uuid, p_titulo text, p_msg text)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare a uuid;
begin
  for a in select id from public.perfis where eh_admin and estado = 'ativa' loop
    perform public._acesso_notificar(a, 'cliente.equipe', p_titulo, p_msg, '#/cliente/' || p_client, null, jsonb_build_object('client_id', p_client));
  end loop;
end $function$;

create or replace function public.cliente_definir_papel(p_client uuid, p_perfil uuid, p_papel text)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare atual text; nome_p text; nome_c text;
declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  if not public._posso_gerir_cliente(p_client) then raise exception 'Só o dono da empresa muda papéis.' using errcode = '42501'; end if;
  if p_papel not in ('dono', 'gestor', 'equipe') then raise exception 'Papel inválido.'; end if;
  select pc.papel into atual from public.perfil_clientes pc where pc.client_id = p_client and pc.perfil_id = p_perfil;
  if atual is null then raise exception 'Essa pessoa não é desta empresa.'; end if;
  update public.perfil_clientes set papel = p_papel where client_id = p_client and perfil_id = p_perfil;
  select nome into nome_p from public.perfis where id = p_perfil;
  select nome into nome_c from public.clientes where id = p_client;
  insert into public.auditoria(autor_id, autor_username, acao, alvo_tipo, alvo_id, alvo_descricao, detalhe)
  values (auth.uid(), (select username from public.perfis where id = auth.uid()), 'cliente_papel', 'perfil', p_perfil, nome_p,
          jsonb_build_object('client_id', p_client, 'antes', atual, 'depois', p_papel));
  if not public.sou_admin() then
    perform public._cliente_avisar_b7(p_client, nome_c || ': papel alterado', coalesce(nome_p, 'Alguém') || ' agora é ' ||
      case p_papel when 'dono' then 'Dono' when 'gestor' then 'Gestor' else 'Equipe' end || '.');
  end if;
end $function$;

-- grants e dono como no banco real (zzz399/zzz404)
revoke all on function public.cliente_cadastro(uuid), public.cliente_cadastro_pessoas(), public.cliente_cadastro_salvar(uuid, jsonb),
  public.cliente_pessoas(uuid), public.cliente_definir_papel(uuid, uuid, text), public._cliente_avisar_b7(uuid, text, text) from public, anon;
grant execute on function public.cliente_cadastro(uuid), public.cliente_cadastro_pessoas(), public.cliente_cadastro_salvar(uuid, jsonb),
  public.cliente_pessoas(uuid), public.cliente_definir_papel(uuid, uuid, text) to authenticated;
revoke all on function public._cliente_avisar_b7(uuid, text, text) from authenticated;
grant execute on function public._cliente_avisar_b7(uuid, text, text) to service_role;
alter function public.cliente_cadastro(uuid) owner to agencias_dono;
alter function public.cliente_cadastro_pessoas() owner to agencias_dono;
alter function public.cliente_cadastro_salvar(uuid, jsonb) owner to agencias_dono;
alter function public.cliente_pessoas(uuid) owner to agencias_dono;
alter function public.cliente_definir_papel(uuid, uuid, text) owner to agencias_dono;
alter function public._cliente_avisar_b7(uuid, text, text) owner to agencias_dono;
delete from public.agencias_funcoes_dono_postgres where funcao = 'public._cliente_avisar_b7(uuid, text, text)'::regprocedure;
-- o esboço não tem a chave única de cliente_responsaveis/clientes_interno do banco real
create unique index if not exists clientes_interno_client_id_zz6 on public.clientes_interno (client_id);

-- ===== a zzz406 (no banco real ela acha as definições acima) =====
\i supabase/sql/zzz406_agencias_rpcs_clientes.sql
-- e de novo: idempotente
\i supabase/sql/zzz406_agencias_rpcs_clientes.sql

-- ===== cenário =====
-- P = parceira com {clientes} · P2 = parceira sem módulo nenhum
-- pa = admin de P · pc = coordenador de P · pp = portal de P (dono de cp) · pq = portal de P (equipe de cp)
-- ab = admin da B7 · pb = portal da B7 (dono de cb) · qa = admin de P2
-- cp = cliente de P · cb = cliente da B7 · cq = cliente de P2
insert into agencias (id, nome, modulos) values
  ('00000000-0000-0000-0000-0000000406aa', 'P rpcs', '{clientes}'),
  ('00000000-0000-0000-0000-0000000406ab', 'P2 rpcs', '{}');
insert into perfis (id, nome, username, papel, eh_admin, funcao, agencia_id) values
  ('00000000-0000-0000-0000-0000000406a1', 'Admin B7 rpcs', 'e6_ab', 'admin', true, null, '00000000-0000-0000-0000-0000000000b7'),
  ('00000000-0000-0000-0000-0000000406a2', 'Portal B7 rpcs', 'e6_pb', 'cliente', false, null, '00000000-0000-0000-0000-0000000000b7'),
  ('00000000-0000-0000-0000-0000000406a3', 'Equipe B7 rpcs', 'e6_eb', 'cliente', false, null, '00000000-0000-0000-0000-0000000000b7'),
  ('00000000-0000-0000-0000-0000000406b1', 'Admin P rpcs', 'e6_pa', 'admin', true, null, '00000000-0000-0000-0000-0000000406aa'),
  ('00000000-0000-0000-0000-0000000406b2', 'Coord P rpcs', 'e6_pc', 'coordenador', false, 'coordenador', '00000000-0000-0000-0000-0000000406aa'),
  ('00000000-0000-0000-0000-0000000406b3', 'Portal P rpcs', 'e6_pp', 'cliente', false, null, '00000000-0000-0000-0000-0000000406aa'),
  ('00000000-0000-0000-0000-0000000406b4', 'Portal Q rpcs', 'e6_pq', 'cliente', false, null, '00000000-0000-0000-0000-0000000406aa'),
  ('00000000-0000-0000-0000-0000000406c1', 'Admin P2 rpcs', 'e6_qa', 'admin', true, null, '00000000-0000-0000-0000-0000000406ab');
insert into clientes (id, nome, agencia_id) values
  ('00000000-0000-0000-0000-0000000406cb', 'Cliente B7 rpcs', '00000000-0000-0000-0000-0000000000b7'),
  ('00000000-0000-0000-0000-0000000406c9', 'Cliente P rpcs', '00000000-0000-0000-0000-0000000406aa'),
  ('00000000-0000-0000-0000-0000000406cc', 'Cliente P2 rpcs', '00000000-0000-0000-0000-0000000406ab');
insert into perfil_clientes (perfil_id, client_id, papel) values
  ('00000000-0000-0000-0000-0000000406b3', '00000000-0000-0000-0000-0000000406c9', 'dono'),
  ('00000000-0000-0000-0000-0000000406b4', '00000000-0000-0000-0000-0000000406c9', 'equipe'),
  ('00000000-0000-0000-0000-0000000406a2', '00000000-0000-0000-0000-0000000406cb', 'dono'),
  ('00000000-0000-0000-0000-0000000406a3', '00000000-0000-0000-0000-0000000406cb', 'equipe');

-- ===== estrutura =====
do $$
declare f text; d text;
begin
  assert to_regprocedure('public.exige_cliente_da_minha_agencia(uuid)') is not null, 'exige_cliente_da_minha_agencia existe';
  assert (select prosecdef from pg_proc where oid = 'public.exige_cliente_da_minha_agencia(uuid)'::regprocedure),
    'exige_cliente_da_minha_agencia é security definer';
  assert pg_temp.dono('public.exige_cliente_da_minha_agencia(uuid)') = 'agencias_dono', 'exige_cliente_da_minha_agencia do agencias_dono';
  assert not has_function_privilege('authenticated', 'public.exige_cliente_da_minha_agencia(uuid)', 'execute')
     and not has_function_privilege('anon', 'public.exige_cliente_da_minha_agencia(uuid)', 'execute'),
    'exige_cliente_da_minha_agencia: authenticated/anon não chamam direto';
  foreach f in array array['public.cliente_cadastro(uuid)', 'public.cliente_cadastro_salvar(uuid,jsonb)',
                           'public.cliente_pessoas(uuid)', 'public.cliente_definir_papel(uuid,uuid,text)'] loop
    d := (select prosrc from pg_proc where oid = f::regprocedure);
    assert position('/* agencias */' in d) = 0, f || ': a guarda velha saiu';
    assert (select count(*) from regexp_matches(d, '/\* agencias:cliente \*/', 'g')) = 1, f || ': uma linha de guarda nova';
    assert d ~ E'\nbegin\n  perform public\\.exige_cliente_da_minha_agencia\\(p_client(e)?\\); /\\* agencias:cliente \\*/\n',
      f || ': a guarda nova é a primeira instrução do BEGIN de topo';
    assert pg_temp.dono(f::regprocedure) = 'agencias_dono', f || ': continua do agencias_dono';
  end loop;
  d := (select prosrc from pg_proc where oid = 'public.cliente_cadastro_pessoas()'::regprocedure);
  assert position('/* agencias */' in d) = 0 and position('agencias:cliente' in d) = 0, 'cliente_cadastro_pessoas: sem guarda';
  assert position('p.agencia_id = public.minha_agencia()' in d) > 0, 'cliente_cadastro_pessoas: filtra por agência';
  assert (select motivo from agencias_funcoes_sem_guarda where assinatura = 'public.cliente_cadastro_pessoas()') = 'filtra por agência',
    'cliente_cadastro_pessoas em agencias_funcoes_sem_guarda';
  assert pg_temp.dono('public._cliente_avisar_b7(uuid,text,text)') = 'postgres', '_cliente_avisar_b7 do postgres';
  assert (select count(*) from regexp_matches((select prosrc from pg_proc where oid = 'public._cliente_avisar_b7(uuid,text,text)'::regprocedure),
                                              ', gen_random_uuid\(\) /\* zzz406: chave do aviso \*/, ', 'g')) = 1,
    '_cliente_avisar_b7 passa um uuid (não null) como pedido de _acesso_notificar';
  assert (select motivo from agencias_funcoes_dono_postgres where funcao = 'public._cliente_avisar_b7(uuid,text,text)'::regprocedure)
         like 'chamada sem sessão%', '_cliente_avisar_b7: exceção "chamada sem sessão"';
  assert has_function_privilege('agencias_dono', 'public._cliente_avisar_b7(uuid,text,text)', 'execute'),
    '_cliente_avisar_b7: o agencias_dono (cliente_definir_papel) chama';
  assert not has_function_privilege('authenticated', 'public._cliente_avisar_b7(uuid,text,text)', 'execute'),
    '_cliente_avisar_b7: authenticated não chama';
end $$;

-- ===== a) cliente_cadastro =====
do $$
declare r text;
begin
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b1', $q$select cliente_cadastro('00000000-0000-0000-0000-0000000406c9')->'cliente'->>'nome'$q$);
  assert r = 'Cliente P rpcs', 'a: parceira lê o cadastro do cliente dela: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b1', $q$select cliente_cadastro('00000000-0000-0000-0000-0000000406cb')::text$q$);
  assert r = 'ERRO:42501:Recurso não liberado para a sua agência.', 'a: parceira no cliente da B7: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b1', $q$select cliente_cadastro('00000000-0000-0000-0000-0000000406cc')::text$q$);
  assert r = 'ERRO:42501:Recurso não liberado para a sua agência.', 'a: parceira no cliente de outra parceira: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b1', $q$select cliente_cadastro('00000000-0000-0000-0000-00000040600f')::text$q$);
  assert r = 'ERRO:42501:Recurso não liberado para a sua agência.', 'a: parceira num id que não existe: a mesma recusa: ' || r;
  -- parceira sem o módulo clientes: nem o próprio cliente
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406c1', $q$select cliente_cadastro('00000000-0000-0000-0000-0000000406cc')::text$q$);
  assert r = 'ERRO:42501:Recurso não liberado para a sua agência.', 'a: parceira sem o módulo clientes: ' || r;
  -- B7: igual a antes no cliente dela; o da parceira, recusado
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406a1', $q$select cliente_cadastro('00000000-0000-0000-0000-0000000406cb')->'cliente'->>'nome'$q$);
  assert r = 'Cliente B7 rpcs', 'a: B7 lê o cadastro do cliente dela: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406a1', $q$select cliente_cadastro('00000000-0000-0000-0000-0000000406c9')::text$q$);
  assert r like 'ERRO:42501:%', 'a: B7 no cliente da parceira: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406a1', $q$select cliente_cadastro('00000000-0000-0000-0000-00000040600f')::text$q$);
  assert r = 'ERRO:P0001:Cliente não encontrado.', 'a: B7 num id que não existe: como antes: ' || r;
end $$;

-- ===== b) cliente_cadastro_salvar =====
do $$
declare r text; pa constant uuid := '00000000-0000-0000-0000-0000000406b1';
begin
  foreach r in array array[
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"pacote_id":"00000000-0000-0000-0000-00000000aa02"}')::text$q$,
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"pacote":{"pacote_id":"00000000-0000-0000-0000-00000000aa02"}}')::text$q$,
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"pacote":{"ajuste":null}}')::text$q$,
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"interno":{"n7_cliente_id":"n7-p"}}')::text$q$,
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"n7_cliente_id":"n7-p"}')::text$q$,
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"logo_n7":"https://n7/logo.png"}')::text$q$,
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"equipe":{"coordenador":"00000000-0000-0000-0000-0000000406a1"}}')::text$q$,
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"equipe":{"coordenador":"00000000-0000-0000-0000-0000000406c1"}}')::text$q$,
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"equipe":{"designer":"00000000-0000-0000-0000-00000040600f"}}')::text$q$,
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"responsaveis":{"coordenador":"00000000-0000-0000-0000-0000000406a1"}}')::text$q$,
      $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406cb', '{"interno":{"cidade":"X"}}')::text$q$] loop
    assert pg_temp.chamar(pa, r) = 'ERRO:42501:Recurso não liberado para a sua agência.', 'b: parceira recusada: ' || r || ' → ' || pg_temp.chamar(pa, r);
  end loop;
  assert (select count(*) from cliente_responsaveis where client_id = '00000000-0000-0000-0000-0000000406c9') = 0, 'b: nada gravado';
  assert (select pacote_id from clientes where id = '00000000-0000-0000-0000-0000000406c9') is null, 'b: pacote não gravado';
  -- campos simples e a equipe da própria agência: ok
  r := pg_temp.chamar(pa, $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"interno":{"cidade":"Salvador - BA"}}')->'interno'->>'cidade'$q$);
  assert r = 'Salvador - BA', 'b: parceira grava campo simples: ' || r;
  r := pg_temp.chamar(pa, $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"equipe":{"coordenador":"00000000-0000-0000-0000-0000000406b2","designer":null}}')->'equipe'->'coordenador'->>'nome'$q$);
  assert r = 'Coord P rpcs', 'b: parceira põe a equipe dela: ' || r;
  -- B7: as chaves que a parceira não grava continuam valendo para ela
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406a1',
         $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406cb', '{"interno":{"n7_cliente_id":"n7-b7"},"logo_n7":"https://n7/b.png","equipe":{"coordenador":"00000000-0000-0000-0000-0000000406a1"}}')->'interno'->>'n7_cliente_id'$q$);
  assert r = 'n7-b7', 'b: B7 grava n7, logo e equipe como antes: ' || r;
  assert (select logo_url from clientes where id = '00000000-0000-0000-0000-0000000406cb') = 'https://n7/b.png', 'b: B7 logo_n7 gravada';
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406a1',
         $q$select cliente_cadastro_salvar('00000000-0000-0000-0000-0000000406c9', '{"interno":{"cidade":"X"}}')::text$q$);
  assert r like 'ERRO:42501:%', 'b: B7 no cliente da parceira: ' || r;
end $$;

-- ===== c) cliente_cadastro_pessoas =====
do $$
declare r text;
begin
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b1', $q$select cliente_cadastro_pessoas()::text$q$);
  assert r not like 'ERRO:%', 'c: parceira chama: ' || r;
  assert position('Coord P rpcs' in r) > 0, 'c: parceira vê a equipe dela: ' || r;
  assert position('B7 rpcs' in r) = 0 and position('P2 rpcs' in r) = 0, 'c: parceira não vê perfil da B7 nem de outra parceira: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406a1', $q$select cliente_cadastro_pessoas()::text$q$);
  assert position('Admin B7 rpcs' in r) > 0 and position('P rpcs' in r) = 0, 'c: B7 vê só a equipe dela: ' || r;
end $$;

-- ===== d) Equipe do portal =====
do $$
declare r text;
begin
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b3',
         $q$select string_agg(nome, ',' order by nome) from cliente_pessoas('00000000-0000-0000-0000-0000000406c9')$q$);
  assert r = 'Portal P rpcs,Portal Q rpcs', 'd: portal da parceira vê a equipe da empresa dele: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b3', $q$select count(*)::text from cliente_pessoas('00000000-0000-0000-0000-0000000406cb')$q$);
  assert r = 'ERRO:42501:Recurso não liberado para a sua agência.', 'd: portal da parceira no cliente da B7: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b3', $q$select count(*)::text from cliente_pessoas('00000000-0000-0000-0000-0000000406cc')$q$);
  assert r = 'ERRO:42501:Recurso não liberado para a sua agência.', 'd: portal da parceira no cliente de outra parceira: ' || r;
  -- portal da B7: igual a antes na empresa dele; a da parceira, recusada
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406a2', $q$select string_agg(nome, ',' order by nome) from cliente_pessoas('00000000-0000-0000-0000-0000000406cb')$q$);
  assert r = 'Equipe B7 rpcs,Portal B7 rpcs', 'd: portal da B7 vê a equipe da empresa dele: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406a2', $q$select count(*)::text from cliente_pessoas('00000000-0000-0000-0000-0000000406c9')$q$);
  assert r like 'ERRO:42501:%', 'd: portal da B7 na empresa da parceira: ' || r;

  -- cliente_definir_papel: o dono do portal da parceira muda o papel; a auditoria (da B7) não recebe; avisa os
  -- eh_admin da agência do cliente (P), não os da B7
  delete from pg_temp.avisos;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b3',
         $q$select cliente_definir_papel('00000000-0000-0000-0000-0000000406c9', '00000000-0000-0000-0000-0000000406b4', 'gestor')::text$q$);
  assert r = '', 'd: portal da parceira muda o papel: ' || r;
  assert (select papel from perfil_clientes where perfil_id = '00000000-0000-0000-0000-0000000406b4') = 'gestor', 'd: papel gravado';
  assert not exists (select 1 from auditoria where alvo_id = '00000000-0000-0000-0000-0000000406b4'), 'd: auditoria da B7 sem dado da parceira';
  assert (select array_agg(dest order by dest) from pg_temp.avisos) = array['00000000-0000-0000-0000-0000000406b1'::uuid],
    'd: aviso só para o eh_admin da agência do cliente: ' || coalesce((select string_agg(dest::text, ',') from pg_temp.avisos), '-');
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b3',
         $q$select cliente_definir_papel('00000000-0000-0000-0000-0000000406cb', '00000000-0000-0000-0000-0000000406a2', 'gestor')::text$q$);
  assert r = 'ERRO:42501:Recurso não liberado para a sua agência.', 'd: portal da parceira no cliente da B7: ' || r;
  -- B7: como antes (auditoria gravada; aviso para os eh_admin da B7)
  delete from pg_temp.avisos;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406a2',
         $q$select cliente_definir_papel('00000000-0000-0000-0000-0000000406cb', '00000000-0000-0000-0000-0000000406a3', 'gestor')::text$q$);
  assert r = '', 'd: portal da B7 muda o papel: ' || r;
  assert exists (select 1 from auditoria where alvo_id = '00000000-0000-0000-0000-0000000406a3' and acao = 'cliente_papel'), 'd: B7 auditada como antes';
  assert exists (select 1 from pg_temp.avisos where dest = '00000000-0000-0000-0000-0000000406a1')
     and not exists (select 1 from pg_temp.avisos a join perfis p on p.id = a.dest where p.agencia_id <> '00000000-0000-0000-0000-0000000000b7'),
    'd: aviso do cliente da B7 só para a B7';
  -- sem sessão (b7-auth, service role): a função do postgres acha o cliente da parceira e avisa a agência dele
  delete from pg_temp.avisos;
  perform set_config('teste.uid', '', false);
  set local role service_role;
  perform public._cliente_avisar_b7('00000000-0000-0000-0000-0000000406c9', 't', 'm');
  reset role;
  assert (select array_agg(dest order by dest) from pg_temp.avisos) = array['00000000-0000-0000-0000-0000000406b1'::uuid],
    'd: sem sessão, aviso para o eh_admin da parceira: ' || coalesce((select string_agg(dest::text, ',') from pg_temp.avisos), '-');
end $$;

-- ===== convergência: o ensaio reaplica a zzz399 (que só conhece a guarda velha) e depois a zzz406 =====
\! grep -vx -e 'begin;' -e 'commit;' supabase/sql/zzz399_agencias_rpcs.sql > /tmp/zzz406-teste-zzz399.sql
\i /tmp/zzz406-teste-zzz399.sql
\! rm -f /tmp/zzz406-teste-zzz399.sql
do $$
declare f text;
begin
  foreach f in array array['public.cliente_cadastro(uuid)', 'public.cliente_cadastro_salvar(uuid,jsonb)', 'public.cliente_pessoas(uuid)',
                           'public.cliente_definir_papel(uuid,uuid,text)', 'public.cliente_cadastro_pessoas()'] loop
    assert position('/* agencias */' in (select prosrc from pg_proc where oid = f::regprocedure)) > 0,
      'convergência: a zzz399 de novo pôs a guarda velha em ' || f;
  end loop;
end $$;
\i supabase/sql/zzz406_agencias_rpcs_clientes.sql
do $$
declare f text; d text; r text;
begin
  foreach f in array array['public.cliente_cadastro(uuid)', 'public.cliente_cadastro_salvar(uuid,jsonb)', 'public.cliente_pessoas(uuid)',
                           'public.cliente_definir_papel(uuid,uuid,text)', 'public.cliente_cadastro_pessoas()'] loop
    d := (select prosrc from pg_proc where oid = f::regprocedure);
    assert position('/* agencias */' in d) = 0, 'convergência: a zzz406 tirou a guarda velha de ' || f;
    assert (select count(*) from regexp_matches(d, '/\* agencias:cliente \*/', 'g')) = case when f like '%pessoas()' then 0 else 1 end,
      'convergência: guarda nova intacta em ' || f;
  end loop;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b1', $q$select cliente_cadastro('00000000-0000-0000-0000-0000000406c9')->'cliente'->>'nome'$q$);
  assert r = 'Cliente P rpcs', 'convergência: parceira lê o cadastro: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b1', $q$select cliente_cadastro_pessoas()::text$q$);
  assert position('Coord P rpcs' in r) > 0, 'convergência: parceira lista a equipe: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b3', $q$select count(*)::text from cliente_pessoas('00000000-0000-0000-0000-0000000406c9')$q$);
  assert r = '2', 'convergência: portal da parceira vê a equipe: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000406b1', $q$select cliente_cadastro('00000000-0000-0000-0000-0000000406cb')::text$q$);
  assert r = 'ERRO:42501:Recurso não liberado para a sua agência.', 'convergência: cliente da B7 continua recusado: ' || r;
end $$;

-- ===== e) verificação =====
do $$
declare v jsonb;
begin
  v := public.agencias_verificar();
  assert (v->>'ok')::boolean, 'e: verificação verde com as guardas novas: ' || coalesce(v->>'erro', v::text);
  assert v->'sem_guarda_aceitas' ? 'cliente_cadastro_pessoas()', 'e: cliente_cadastro_pessoas aceita sem guarda';
end $$;
-- funções falsas: sem guarda nenhuma; marcador com variável que não é parâmetro; marcador com EXCEPTION
create function public.zz_rpc_falsa(p uuid) returns int language plpgsql security definer as $$
begin
  return 1;
end $$;
create function public.zz_rpc_variavel(p uuid) returns int language plpgsql security definer as $$
declare v uuid;
begin
  perform public.exige_cliente_da_minha_agencia(v); /* agencias:cliente */
  return 1;
end $$;
create function public.zz_rpc_engole(p uuid) returns int language plpgsql security definer as $$
begin
  perform public.exige_cliente_da_minha_agencia(p); /* agencias:cliente */
  return 1;
exception when others then
  return 0;
end $$;
create function public.zz_rpc_certa(p uuid) returns int language plpgsql security definer as $$
begin
  perform public.exige_cliente_da_minha_agencia(p); /* agencias:cliente */
  return 1;
end $$;
-- (zzz406, rodada 1) o parâmetro precisa ser de entrada e uuid; a linha precisa estar no PRIMEIRO begin
create function public.zz_rpc_tabela(p uuid) returns table (cid uuid) language plpgsql security definer as $$
begin
  perform public.exige_cliente_da_minha_agencia(cid); /* agencias:cliente */
  return;
end $$;
create function public.zz_rpc_texto(p text) returns int language plpgsql security definer as $$
begin
  perform public.exige_cliente_da_minha_agencia(p); /* agencias:cliente */
  return 1;
end $$;
create function public.zz_rpc_tardia(p uuid) returns int language plpgsql security definer as $$
declare v int;
begin
  v := 1;
begin
  perform public.exige_cliente_da_minha_agencia(p); /* agencias:cliente */
end;
  return v;
end $$;
alter function public.zz_rpc_tabela(uuid) owner to agencias_dono;
alter function public.zz_rpc_texto(text) owner to agencias_dono;
alter function public.zz_rpc_tardia(uuid) owner to agencias_dono;
grant execute on function public.zz_rpc_tabela(uuid), public.zz_rpc_texto(text), public.zz_rpc_tardia(uuid) to authenticated;
alter function public.zz_rpc_falsa(uuid) owner to agencias_dono;
alter function public.zz_rpc_variavel(uuid) owner to agencias_dono;
alter function public.zz_rpc_engole(uuid) owner to agencias_dono;
alter function public.zz_rpc_certa(uuid) owner to agencias_dono;
grant execute on function public.zz_rpc_falsa(uuid), public.zz_rpc_variavel(uuid), public.zz_rpc_engole(uuid), public.zz_rpc_certa(uuid)
  to authenticated;
do $$
declare v jsonb; e text;
begin
  v := public.agencias_verificar();
  e := coalesce(v->>'erro', '');
  assert position('zz_rpc_falsa(uuid) (sem guarda)' in e) > 0, 'e: função falsa sem guarda acusada: ' || e;
  assert position('zz_rpc_variavel(uuid) (sem guarda)' in e) > 0, 'e: marcador com variável que não é parâmetro acusado: ' || e;
  assert position('zz_rpc_engole(uuid) (sem guarda)' in e) > 0, 'e: marcador com EXCEPTION acusado: ' || e;
  assert position('zz_rpc_tabela(uuid) (sem guarda)' in e) > 0, 'e: marcador com coluna de RETURNS TABLE acusado: ' || e;
  assert position('zz_rpc_texto(text) (sem guarda)' in e) > 0, 'e: marcador com parâmetro que não é uuid acusado: ' || e;
  assert position('zz_rpc_tardia(uuid) (sem guarda)' in e) > 0, 'e: marcador fora do primeiro begin acusado: ' || e;
  assert position('zz_rpc_certa' in e) = 0, 'e: marcador certo aceito: ' || e;
  assert position('cliente_' in e) = 0, 'e: as RPCs liberadas aceitas: ' || e;
end $$;

rollback;
