-- Asserções da zzz407 (etapa 3, tarefa 5): agencias_verificar() prova, sempre desfeito, o módulo restrito (P_VERIF só
-- com clientes), a escrita como parceira, o portal da parceira e o da B7, as RPCs liberadas chamadas com cliente da B7 e
-- as sondas da tarefa 4 (cliente_definir_papel pelo portal da parceira, _cliente_avisar_b7 sem sessão, auditoria).
-- Roda DEPOIS da zzz402 em diante (agencias.sh: agencias-etapa[2-9]*). Tudo numa transação desfeita no fim.
\set ON_ERROR_STOP 1
begin;
do $$ begin perform set_config('teste.uid', '', false); end $$;

-- ===== a) esboço: verde, com o bloco etapa3 só de contagens =====
do $$
declare v jsonb := public.agencias_verificar(); e jsonb;
begin
  assert (v ->> 'ok')::boolean and not v ? 'erro', 'a: verificação verde: ' || v::text;
  e := v -> 'etapa3';
  assert e is not null, 'a: tem etapa3: ' || v::text;
  assert (e ->> 'tabelas_mapa')::int >= 11, 'a: as tabelas do mapa conferidas: ' || e::text;
  assert (e ->> 'tabelas_fora_mapa')::int > 0, 'a: tabelas com cliente fora do mapa conferidas: ' || e::text;
  assert (e ->> 'linhas_mapa')::int > 0, 'a: a parceira viu as linhas dela no mapa: ' || e::text;
  assert (e ->> 'portal_relacoes')::int > (e ->> 'tabelas_mapa')::int, 'a: portal conferido em toda relação com cliente: ' || e::text;
  assert (e ->> 'semeadas_cb')::int > 0 and e ? 'puladas_cb', 'a: semeadura contada: ' || e::text;
  assert (e ->> 'tabelas_mapa_sem_linha')::int = 0 and e -> 'tabelas_mapa_sem_linha_nomes' = '[]'::jsonb,
    'a: toda tabela do mapa com linha de cli_p (linha cheia onde só a coluna do cliente não entra): ' || e::text;
  assert (e #>> '{escrita,insert_cai_na_agencia}')::boolean, 'a: insert sem agência cai na P_VERIF: ' || e::text;
  assert (e #>> '{escrita,update_b7}')::int = 0 and (e #>> '{escrita,delete_b7}')::int = 0, 'a: update/delete da B7: 0: ' || e::text;
  assert e #>> '{escrita,produtos_b7_sqlstate}' = '42501', 'a: produtos com cliente da B7: 42501: ' || e::text;
  -- no esboço as RPCs e as funções das sondas são stubs (sem security definer): puladas, mas contadas
  assert (e ->> 'rpcs')::int = 0, 'a: nenhuma RPC com a guarda nova no esboço: ' || e::text;
  assert e #> '{sondas,puladas}' = '["portal_definir_papel", "avisar_sem_sessao"]'::jsonb, 'a: sondas puladas no esboço: ' || e::text;
  assert (e #>> '{sondas,aviso_b7}')::int = 0 and (e #>> '{sondas,auditoria_parceira}')::int = 0, 'a: nada vazou: ' || e::text;
  assert e -> 'tempos' ?& array['preparo', 'mapa', 'portal', 'rpcs', 'escrita', 'sondas'], 'a: tempos por fase: ' || e::text;
end $$;

-- ===== b) portal: uma política permissiva falsa que vaza produtos para todo authenticated =====
create policy zz_vaza on public.produtos as permissive for select to authenticated using (true);
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert v ? 'erro', 'b: vazamento acusado: ' || v::text;
  assert e ~ 'produtos \(portal da parceira vê [0-9]+ linhas de outro cliente\)', 'b: portal da parceira: ' || e;
  assert e ~ 'produtos \(portal da B7 vê [0-9]+ linhas do cliente da parceira\)', 'b: portal da B7: ' || e;
end $$;
drop policy zz_vaza on public.produtos;

-- ===== c) módulo restrito: produtos fora do mapa fecha (sem erro); no mapa, escondida ou fora do mapa e aberta, erro =====
delete from public.agencias_tabelas_modulo where tabela = 'produtos';
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert position('produtos (parceira vê 0 de 1 linhas dela no mapa)' in e) = 0, 'c: fora do mapa não é cobrado como do mapa: ' || e;
  assert (v #>> '{etapa3,tabelas_mapa}')::int >= 10, 'c: ' || v::text;
end $$;
insert into public.agencias_tabelas_modulo (tabela, modulo) values ('produtos', 'clientes');
-- no mapa, mas uma restritiva esconde da parceira a linha dela: visibilidade errada numa linha semeada é erro
create policy zz_esconde on public.produtos as restrictive for select to authenticated using (not public.sou_parceira());
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert position('produtos (parceira vê 0 de 1 linhas dela no mapa)' in e) > 0, 'c: linha dela escondida acusada: ' || e;
end $$;
drop policy zz_esconde on public.produtos;
-- e uma tabela com cliente fora do mapa que a parceira enxerga (camada que esquece o termo do módulo)
delete from public.agencias_tabelas_modulo where tabela = 'produtos';
alter policy agencia_camada on public.produtos using (true);
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert e ~ 'produtos \(fora do mapa, parceira só com clientes vê [0-9]+ linhas\)', 'c: tabela fora do mapa aberta acusada: ' || e;
end $$;
rollback;

-- ===== d) escrita: sem o gatilho do dono, o insert sem agência não cai na P_VERIF =====
begin;
do $$ begin perform set_config('teste.uid', '', false); end $$;
alter table public.clientes disable trigger clientes_agencia_dono;
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert e like '%insert em clientes sem agência (SQLSTATE %', 'd: insert sem agência acusado: ' || e;
  assert (v #>> '{etapa3,escrita,insert_cai_na_agencia}')::boolean = false, 'd: booleano falso: ' || v::text;
end $$;
rollback;

-- ===== f) fail closed: sem o interruptor dos testes, stub é erro; função ausente é erro sempre; mapa sem linha =====
begin;
do $$ begin perform set_config('teste.uid', '', false); end $$;
do $$
declare v jsonb; e text;
begin
  perform set_config('agencias.esboco_stubs', '', false);   -- como no banco real (o interruptor é só dos testes)
  v := public.agencias_verificar(); e := coalesce(v ->> 'erro', '');
  perform set_config('agencias.esboco_stubs', 'on', false);
  assert position('portal_definir_papel (não rodou: não é security definer)' in e) > 0, 'f: stub sem o interruptor: ' || e;
  assert position('avisar_sem_sessao (não rodou: não é security definer)' in e) > 0, 'f: stub sem o interruptor (aviso): ' || e;
  assert position('rpcs (nenhuma RPC liberada com a guarda da zzz406)' in e) > 0, 'f: nenhuma RPC liberada: ' || e;
end $$;
alter function public._cliente_avisar_b7(uuid, text, text) rename to zz_avisar_sumida;
alter function public.cliente_definir_papel(uuid, uuid, text) rename to zz_papel_sumida;
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert position('avisar_sem_sessao (não rodou: função ausente)' in e) > 0, 'f: função ausente, mesmo com o interruptor: ' || e;
  assert position('portal_definir_papel (não rodou: função ausente)' in e) > 0, 'f: função ausente (papel): ' || e;
  assert v #> '{etapa3,sondas,puladas}' = '[]'::jsonb, 'f: ausente não é pulada: ' || v::text;
end $$;
alter function public.zz_avisar_sumida(uuid, text, text) rename to _cliente_avisar_b7;
alter function public.zz_papel_sumida(uuid, uuid, text) rename to cliente_definir_papel;
-- tabela do mapa onde nem a linha cheia entra (CHECK sem literal): sem linha semeada, visibilidade não provada = erro
create table public.zz_mapa_sem_linha (id uuid primary key default gen_random_uuid(), client_id uuid, x int not null check (x > 5));
alter table public.zz_mapa_sem_linha enable row level security;
select public.agencias_camada_aplicar('public.zz_mapa_sem_linha');
insert into public.agencias_tabelas_modulo (tabela, modulo) values ('zz_mapa_sem_linha', 'clientes');
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert position('zz_mapa_sem_linha (no mapa, sem linha semeada: visibilidade não provada)' in e) > 0, 'f: mapa sem linha: ' || e;
  assert v #> '{etapa3,tabelas_mapa_sem_linha_nomes}' = '["zz_mapa_sem_linha"]'::jsonb, 'f: nome da tabela sem linha: ' || v::text;
end $$;
drop table public.zz_mapa_sem_linha;
delete from public.agencias_tabelas_modulo where tabela = 'zz_mapa_sem_linha';
-- tabela do mapa de um módulo que a P_VERIF (só clientes) não tem: conta como fora do mapa (fechada), sem erro
update public.agencias_tabelas_modulo set modulo = 'design' where tabela = 'produtos';
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert (v ->> 'ok')::boolean and not v ? 'erro', 'f: módulo que ela não tem = fora do mapa: ' || v::text;
  assert (v #>> '{etapa3,tabelas_mapa}')::int = 10, 'f: produtos fora da conta do mapa: ' || v::text;
end $$;
rollback;

-- ===== e) RPCs e sondas com as definições do banco real (o esboço só tem stubs) =====
begin;
do $$ begin perform set_config('teste.uid', '', false); end $$;
-- _acesso_notificar (corpo só no banco real): grava a notificação
create or replace function public._acesso_notificar(p_dest uuid, p_tipo text, p_titulo text, p_msg text, p_link text, p_pedido uuid, p_dados jsonb)
returns void language sql as $$
  insert into public.notificacoes (destinatario_id, evento_id, tipo, titulo, mensagem, link, dados)
  values (p_dest, gen_random_uuid(), p_tipo, p_titulo, p_msg, p_link, p_dados)
$$;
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
revoke all on function public.cliente_definir_papel(uuid, uuid, text), public._cliente_avisar_b7(uuid, text, text) from public, anon;
grant execute on function public.cliente_definir_papel(uuid, uuid, text) to authenticated;
revoke all on function public._cliente_avisar_b7(uuid, text, text) from authenticated;
grant execute on function public._cliente_avisar_b7(uuid, text, text) to service_role;
alter function public.cliente_definir_papel(uuid, uuid, text) owner to agencias_dono;
alter function public._cliente_avisar_b7(uuid, text, text) owner to agencias_dono;
delete from public.agencias_funcoes_dono_postgres where funcao = 'public._cliente_avisar_b7(uuid, text, text)'::regprocedure;
\i supabase/sql/zzz406_agencias_rpcs_clientes.sql
-- um admin ativo da B7 (o aviso sem o filtro de agência chegaria nele)
insert into public.perfis (id, nome, username, papel, eh_admin, funcao, estado, agencia_id)
values ('00000000-0000-0000-0000-0000000407a1', 'Admin B7 verif', 'e7_ab', 'admin', true, null, 'ativa', '00000000-0000-0000-0000-0000000000b7');

do $$
declare v jsonb := public.agencias_verificar(); e jsonb := v -> 'etapa3';
begin
  assert (v ->> 'ok')::boolean and not v ? 'erro', 'e: verde com as definições reais: ' || v::text;
  assert (e ->> 'rpcs')::int = 1 and e -> 'rpcs_nomes' = '["cliente_definir_papel(uuid,uuid,text)"]'::jsonb, 'e: RPC liberada chamada: ' || e::text;
  assert (e #>> '{sondas,portal_definir_papel}')::boolean and e #>> '{sondas,portal_definir_papel_sqlstate}' is null,
    'e: portal da parceira muda o papel: ' || e::text;
  assert (e #>> '{sondas,avisar_sem_sessao}')::boolean and (e #>> '{sondas,aviso_parceira}')::boolean,
    'e: aviso sem sessão chega ao admin da parceira: ' || e::text;
  assert (e #>> '{sondas,aviso_b7}')::int = 0 and (e #>> '{sondas,auditoria_parceira}')::int = 0, 'e: nada para a B7: ' || e::text;
  assert e #> '{sondas,puladas}' = '[]'::jsonb, 'e: nenhuma sonda pulada: ' || e::text;
end $$;

-- guarda no 2º argumento (uuid de entrada, a regra da zzz406): descoberta e chamada com cb nele
create function public.zz_rpc_segundo(p_x text, p_c uuid) returns int language plpgsql security definer as $$
begin
  perform public.exige_cliente_da_minha_agencia(p_c); /* agencias:cliente */
  return 1;
end $$;
alter function public.zz_rpc_segundo(text, uuid) owner to agencias_dono;
grant execute on function public.zz_rpc_segundo(text, uuid) to authenticated;
-- aviso que a escrita (antes das sondas) manda a um admin da B7: fica antes da linha de base, não conta como da sonda
create function pg_temp.avisa_b7() returns trigger language plpgsql security definer as $$
begin
  if new.nome like 'zzverif-%-n' then
    insert into public.notificacoes (destinatario_id, evento_id, tipo, titulo) values ('00000000-0000-0000-0000-0000000407a1', gen_random_uuid(), 'x', new.nome);
  end if;
  return new;
end $$;
create trigger zz_avisa_b7 after insert on public.clientes for each row execute function pg_temp.avisa_b7();
-- a b7-auth chama pelo PostgREST com a service key: claims com o papel service_role
create or replace function public._cliente_avisar_b7(p_client uuid, p_titulo text, p_msg text)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare a uuid;
begin
  if auth.uid() is null   -- sem sessão (a b7-auth): só com as claims de service_role do PostgREST
     and (coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role'
     or coalesce(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role' is distinct from 'service_role') then
    raise exception 'sem claims de service_role' using errcode = 'P0001';
  end if;
  for a in select id from public.perfis where eh_admin and estado = 'ativa'
                                        and agencia_id = (select c.agencia_id from public.clientes c where c.id = p_client) loop
    perform public._acesso_notificar(a, 'cliente.equipe', p_titulo, p_msg, '#/cliente/' || p_client, null, jsonb_build_object('client_id', p_client));
  end loop;
end $function$;
do $$
declare v jsonb := public.agencias_verificar(); e jsonb := v -> 'etapa3';
begin
  assert (v ->> 'ok')::boolean and not v ? 'erro', 'e: guarda no 2º argumento, aviso antes da base, claims: ' || v::text;
  assert e -> 'rpcs_nomes' ? 'zz_rpc_segundo(text,uuid)', 'e: RPC com a guarda no 2º argumento chamada: ' || e::text;
  assert (e #>> '{sondas,aviso_b7}')::int = 0 and (e #>> '{sondas,aviso_parceira}')::boolean, 'e: só os avisos das sondas: ' || e::text;
end $$;
drop function public.zz_rpc_segundo(text, uuid);
drop trigger zz_avisa_b7 on public.clientes;

-- RPC com o marcador num ramo que não roda: a parceira chama com o cliente da B7 e passa
create function public.zz_rpc_morta(p uuid) returns int language plpgsql security definer as $$
begin
  if false then
  perform public.exige_cliente_da_minha_agencia(p); /* agencias:cliente */
  end if;
  return 1;
end $$;
alter function public.zz_rpc_morta(uuid) owner to agencias_dono;
grant execute on function public.zz_rpc_morta(uuid) to authenticated;
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert position('zz_rpc_morta(uuid) (cliente da B7 como parceira: sem erro)' in e) > 0, 'e: RPC sem recusa acusada (parceira): ' || e;
  assert position('zz_rpc_morta(uuid) (cliente da B7 como portal da parceira: sem erro)' in e) > 0, 'e: (portal): ' || e;
end $$;
drop function public.zz_rpc_morta(uuid);
-- RPC stable com a guarda certa: a chamada não pode ser cortada pelo planejador (resultado sem uso) — 42501, sem erro
create function public.zz_rpc_estavel(p uuid) returns jsonb language plpgsql stable security definer as $$
begin
  perform public.exige_cliente_da_minha_agencia(p); /* agencias:cliente */
  return '{}'::jsonb;
end $$;
alter function public.zz_rpc_estavel(uuid) owner to agencias_dono;
grant execute on function public.zz_rpc_estavel(uuid) to authenticated;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert (v ->> 'ok')::boolean and not v ? 'erro', 'e: RPC stable com guarda: verde: ' || v::text;
  assert v #> '{etapa3,rpcs_nomes}' ? 'zz_rpc_estavel(uuid)', 'e: RPC stable chamada: ' || v::text;
end $$;
drop function public.zz_rpc_estavel(uuid);

-- aviso sem o filtro de agência (a definição antes da zzz406): chega ao admin da B7
create or replace function public._cliente_avisar_b7(p_client uuid, p_titulo text, p_msg text)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
declare a uuid;
begin
  for a in select id from public.perfis where eh_admin and estado = 'ativa' loop
    perform public._acesso_notificar(a, 'cliente.equipe', p_titulo, p_msg, '#/cliente/' || p_client, null, jsonb_build_object('client_id', p_client));
  end loop;
end $function$;
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert e ~ 'aviso_b7 \([0-9]+ avisos da sonda a perfil de outra agência\)', 'e: aviso para a B7 acusado: ' || e;
  assert (v #>> '{etapa3,sondas,aviso_b7}')::int > 0, 'e: contagem: ' || v::text;
end $$;
-- nenhum aviso (nem à parceira)
create or replace function public._cliente_avisar_b7(p_client uuid, p_titulo text, p_msg text)
 returns void language plpgsql security definer set search_path to 'public'
as $function$ begin null; end $function$;
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert position('aviso_parceira (o aviso sem sessão não chegou ao admin da parceira)' in e) > 0, 'e: aviso que não chega acusado: ' || e;
  assert (v #>> '{etapa3,sondas,aviso_parceira}')::boolean = false, 'e: booleano: ' || v::text;
end $$;

-- a auditoria da B7 recebe a linha da mudança de papel feita pelo portal da parceira
create function pg_temp.audita() returns trigger language plpgsql security definer as $$
begin
  insert into public.auditoria (autor_id, acao, alvo_tipo, alvo_id) values (auth.uid(), 'zz', 'perfil', new.perfil_id);
  return new;
end $$;
create trigger zz_audita after update on public.perfil_clientes for each row execute function pg_temp.audita();
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert e ~ 'auditoria_parceira \(1 linhas da parceira na auditoria da B7\)', 'e: auditoria acusada: ' || e;
  assert (v #>> '{etapa3,sondas,auditoria_parceira}')::int = 1, 'e: contagem: ' || v::text;
end $$;
drop trigger zz_audita on public.perfil_clientes;

-- o portal da parceira não consegue mudar o papel: erro só com o SQLSTATE
create function pg_temp.trava_papel() returns trigger language plpgsql as $$
begin
  if public.sou_parceira() then raise exception 'travado' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger zz_trava_papel before update on public.perfil_clientes for each row execute function pg_temp.trava_papel();
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert position('portal_definir_papel (SQLSTATE P0001)' in e) > 0 and position('travado' in e) = 0, 'e: papel recusado acusado: ' || e;
  assert (v #>> '{etapa3,sondas,portal_definir_papel}')::boolean = false
     and v #>> '{etapa3,sondas,portal_definir_papel_sqlstate}' = 'P0001', 'e: booleano e SQLSTATE: ' || v::text;
end $$;
rollback;

-- ===== f) auth.*: o agencias_dono não tem USAGE em auth (como no banco real; esbocos-auth.sql desfaz o grant) =====
begin;
do $$ begin perform set_config('teste.uid', '', false); end $$;
do $$ begin
  assert not has_schema_privilege('agencias_dono', 'auth', 'USAGE'), 'f: agencias_dono sem USAGE em auth';
end $$;
-- função do agencias_dono que cita auth.uid(), e uma dele que chama uma invoker que cita
create function public.zz_dono_cita_auth() returns uuid language sql stable security definer set search_path = public
as $$ select auth.uid() $$;
create function public.zz_inv_cita_auth() returns uuid language sql stable set search_path = public as $$ select auth.uid() $$;
create function public.zz_dono_chama_inv() returns uuid language sql stable security definer set search_path = public
as $$ select public.zz_inv_cita_auth() $$;
revoke all on function public.zz_dono_cita_auth(), public.zz_dono_chama_inv() from public, anon, authenticated;
alter function public.zz_dono_cita_auth() owner to agencias_dono;
alter function public.zz_dono_chama_inv() owner to agencias_dono;
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  assert position('zz_dono_cita_auth() (cita auth.* e roda como agencias_dono)' in e) > 0, 'f: definer do agencias_dono que cita auth: ' || e;
  assert position('zz_inv_cita_auth() (cita auth.* e roda como agencias_dono)' in e) > 0, 'f: invoker chamada pelo agencias_dono: ' || e;
  assert position('zz_dono_chama_inv() (cita' in e) = 0, 'f: quem só chama a invoker não é acusado por ela: ' || e;
  assert position('sonda agencias_dono' in e) = 0, 'f: a sonda passa: ' || e;
end $$;
drop function public.zz_dono_cita_auth(), public.zz_dono_chama_inv(), public.zz_inv_cita_auth();
-- política que, avaliada como agencias_dono, busca um nome em auth: a sonda acusa (sem sessão e com sessão)
create function public.zz_pol_auth() returns boolean language plpgsql stable as $$ begin return auth.uid() is null or true; end $$;
create policy zz_pol_auth on public.clientes as restrictive for select to public using (public.zz_pol_auth());
do $$
declare v jsonb := public.agencias_verificar(); e text := coalesce(v ->> 'erro', '');
begin
  -- (com sessão de um uid sem perfil a agencia_camada, avaliada antes — ordem do nome —, já corta toda linha e a
  -- política nova nem é chamada: só a passada sem sessão é conferida aqui)
  assert position('sonda agencias_dono sem sessão em public.clientes (SQLSTATE 42501: permission denied for schema auth)' in e) > 0,
    'f: sonda acusa auth: ' || e;
end $$;
rollback;
