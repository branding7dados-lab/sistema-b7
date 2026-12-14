-- Asserções da zzz409 (etapa 3, tarefa 2: a B7 fica cega para a parceira no código que roda como dono).
-- Roda DEPOIS da zzz402 em diante (o agencias.sh aplica as novas pelo aplicador e só então roda agencias-etapa[2-9]*).
-- Monta o cenário com funções "da B7" do postgres e reaplica a zzz409 (\i) para trocá-las de dono, como aconteceria
-- no banco real. Tudo numa transação desfeita no fim: não deixa dado para os testes seguintes.
--
-- Diferença do banco real: aqui o postgres é SUPERUSUÁRIO (ignora o RLS, como o postgres do Supabase com bypassrls,
-- e passa em toda checagem de privilégio). Por isso "negados" é sempre vazio aqui e a troca de dono não precisa de
-- CREATE no esquema nem de ser membro do agencias_dono. O agencias_dono, por outro lado, é igual ao do banco real
-- (sem superusuário, sem bypassrls): o RLS vale dentro das funções dele exatamente como lá.
\set ON_ERROR_STOP 1
begin;

create or replace function pg_temp.sou(p uuid) returns void language sql as $$ select set_config('teste.uid', coalesce(p::text, ''), false) $$;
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
-- sem sessão nenhuma, como o postgres de uma rotina agendada (cron.job roda como postgres)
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

-- ===== cenário =====
-- P = agência parceira · PA = admin de P · AB = admin da B7 · PO = portal da B7
-- cp = cliente de P (nome-marcador) · cb = cliente da B7
insert into agencias (id, nome, modulos)
select '00000000-0000-0000-0000-0000000404aa', 'P dono', a.modulos from agencias a where a.id = '00000000-0000-0000-0000-0000000000b7';
insert into perfis (id, nome, username, papel, eh_admin, funcao, agencia_id) values
  ('00000000-0000-0000-0000-0000000404a1', 'Admin B7 dono', 'e3_ab', 'admin', true, null, '00000000-0000-0000-0000-0000000000b7'),
  ('00000000-0000-0000-0000-0000000404b1', 'Admin P dono', 'e3_pa', 'admin', true, null, '00000000-0000-0000-0000-0000000404aa'),
  ('00000000-0000-0000-0000-0000000404c1', 'Portal B7 dono', 'e3_po', 'cliente', false, null, '00000000-0000-0000-0000-0000000000b7'),
  ('00000000-0000-0000-0000-0000000404b2', 'Portal P dono', 'e3_pp', 'cliente', false, null, '00000000-0000-0000-0000-0000000404aa');
insert into clientes (id, nome, agencia_id) values
  ('00000000-0000-0000-0000-0000000404c9', 'zzmarca-cp-404', '00000000-0000-0000-0000-0000000404aa'),
  ('00000000-0000-0000-0000-0000000404cb', 'Cliente B7 dono 404', '00000000-0000-0000-0000-0000000000b7');
-- cada portal é dono do cliente da agência dele (o portal do esboço só passa no cliente ligado: esbocos-agencias-portal.sql)
insert into perfil_clientes (perfil_id, client_id, papel) values
  ('00000000-0000-0000-0000-0000000404c1', '00000000-0000-0000-0000-0000000404cb', 'dono'),
  ('00000000-0000-0000-0000-0000000404b2', '00000000-0000-0000-0000-0000000404c9', 'dono');
insert into produtos (client_id, nome) values
  ('00000000-0000-0000-0000-0000000404c9', 'produto cp'),
  ('00000000-0000-0000-0000-0000000404cb', 'produto cb'),
  ('00000000-0000-0000-0000-0000000404cb', 'produto cb 2');
insert into conteudos (client_id, titulo, visivel_cliente) values
  ('00000000-0000-0000-0000-0000000404c9', 'conteúdo cp', true), ('00000000-0000-0000-0000-0000000404cb', 'conteúdo cb', true);
insert into site_itens (tipo, cliente_nome, avatar_url) values
  ('video', 'zzmarca-cp-404', 'antigo-cp'), ('video', 'Cliente B7 dono 404', 'antigo-cb');

-- funções "da B7", do postgres, como as do banco real (security definer, sem filtro de agência)
create function public.zz_lista_clientes() returns text[] language sql stable security definer set search_path = public
as $$ select array_agg(nome::text order by nome) from public.clientes $$;
grant execute on function public.zz_lista_clientes() to authenticated, anon;
create function public.zz_cron_conta() returns bigint language sql stable security definer set search_path = public
as $$ select count(*) from public.produtos $$;
revoke all on function public.zz_cron_conta() from public, anon, authenticated;   -- só a rotina agendada (postgres)
-- lê a view de dono conteudos_portal (embrulhada pela zzz398) — no banco real, o que um cron "da B7" faria
create function public.zz_conteudos_portal() returns text language sql stable security definer set search_path = public
as $$ select coalesce(string_agg(client_id::text, ',' order by client_id), '') from public.conteudos_portal $$;
revoke all on function public.zz_conteudos_portal() from public, anon, authenticated;
-- relação FORA de public com RLS (como cron.job, storage.buckets): quem a cita (direto ou por uma função chamada,
-- mesmo invoker) fica do postgres — dentro do agencias_dono ela perderia linhas em silêncio
create schema zz_fora;
create table zz_fora.registros (n int);
alter table zz_fora.registros enable row level security;
create function public.zz_le_fora() returns bigint language sql stable security definer set search_path = public
as $$ select count(*) from zz_fora.registros $$;
create function public.zz_ajuda_fora() returns bigint language sql stable set search_path = public
as $$ select count(*) from "zz_fora"."registros" $$;
create function public.zz_chama_ajuda() returns bigint language sql stable security definer set search_path = public
as $$ select public.zz_ajuda_fora() $$;
revoke all on function public.zz_le_fora(), public.zz_chama_ajuda() from public, anon, authenticated;
-- lista a equipe (como um cron que avisa todo admin)
create function public.zz_lista_perfis() returns text language sql stable security definer set search_path = public
as $$ select string_agg(username, ',' order by username) from public.perfis where username like 'e3\_%' $$;
revoke all on function public.zz_lista_perfis() from public, anon, authenticated;
-- quem é current_user dentro de uma security definer (é o que a agencia_camada enxerga)
create function public.zz_quem() returns text language sql stable security definer set search_path = public
as $$ select current_user::text $$;
revoke all on function public.zz_quem() from public, anon, authenticated;
-- gatilho de clientes que escreve numa tabela da B7 (site_itens): a definição de supabase/sql/zzz334_site_avatar_cache.sql
create or replace function public._site_avatar_segue_logo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.logo_url is distinct from old.logo_url or new.nome is distinct from old.nome then
    update public.site_itens set avatar_url = new.logo_url
     where lower(trim(cliente_nome)) = lower(trim(new.nome));
  end if;
  return new;
end $$;
revoke all on function public._site_avatar_segue_logo() from public, anon, authenticated;
create or replace trigger clientes_site_avatar after update of logo_url, nome on public.clientes
  for each row execute function public._site_avatar_segue_logo();
-- gatilho de clientes que escreve em tabela COM cliente (clientes_interno): supabase/sql/migration_portal_notas_internas.sql
create unique index if not exists clientes_interno_client_id_zz on public.clientes_interno (client_id);   -- o esboço não tem o PK
create or replace function public._clientes_separar_interno()
 returns trigger language plpgsql security definer set search_path to 'public'
as $function$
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
create trigger aa_clientes_separar_interno before insert or update on public.clientes
  for each row execute function public._clientes_separar_interno();
-- gatilho de tabela com cliente (produtos) que escreve numa tabela SEM cliente, fechada para a parceira (como um
-- _auditar_cliente_excluido que grava numa auditoria geral). Tabela nova depois da zzz409: camada + agencias_dono_tudo.
create table public.zz_auditoria (id bigserial primary key, o_que text not null);
alter table public.zz_auditoria enable row level security;
create policy zz_auditoria_ler on public.zz_auditoria for select to authenticated using (true);
create policy agencia_camada on public.zz_auditoria as restrictive for all to public
  using ((select not public.sou_parceira())) with check ((select not public.sou_parceira()));
create policy agencias_dono_tudo on public.zz_auditoria for all to agencias_dono using (true) with check (true);
create function public.zz_audita_produto() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.zz_auditoria (o_que) values ('produto ' || new.id);
  return new;
end $$;
revoke all on function public.zz_audita_produto() from public, anon, authenticated;
create trigger zz_audita_produto after insert on public.produtos for each row execute function public.zz_audita_produto();

-- "antes" (tudo do postgres): a B7 enxerga a parceira pelas funções, o portal enxerga o que enxerga hoje
create temp table antes as
select pg_temp.chamar('00000000-0000-0000-0000-0000000404a1', 'select public.zz_lista_clientes()::text') as ab,
       pg_temp.chamar('00000000-0000-0000-0000-0000000404c1', 'select public.zz_lista_clientes()::text') as po,
       pg_temp.chamar(null, 'select public.zz_lista_clientes()::text') as anon,
       pg_temp.sem_sessao('select public.zz_cron_conta()::text') as cron;
do $$ begin
  assert (select ab from antes) like '%zzmarca-cp-404%', 'antes: o admin da B7 via a parceira pela função do postgres (o vazamento)';
  assert (select cron from antes)::bigint = (select count(*) from produtos), 'antes: a rotina conta tudo';
  assert pg_temp.dono('public.zz_lista_clientes()') = 'postgres', 'antes: do postgres';
end $$;

-- b7-auth chama estas com service role e sem sessão; no esboço são stubs invoker — aqui, as definições reais (definer)
create or replace function public.resolver_login(p_username text)
returns table (perfil_id uuid, estado text, papel text)
language sql stable security definer set search_path = public
as $$
  select p.id, p.estado, p.papel
    from public.perfis p
   where lower(p.username) = lower(p_username)
$$;
revoke all on function public.resolver_login(text) from public, anon, authenticated;
create or replace function public.ponte_usar(p_jti uuid, p_perfil uuid)
returns boolean language plpgsql security definer set search_path to 'public' as $$
declare n int;
begin
  delete from public.ponte_usados where usado_em < now() - interval '1 day';
  insert into public.ponte_usados (jti, perfil_id) values (p_jti, p_perfil) on conflict (jti) do nothing;
  get diagnostics n = row_count;
  return n = 1;
end $$;
revoke all on function public.ponte_usar(uuid, uuid) from public, anon, authenticated;
-- a modulos_niveis do banco real (zzz216, não versionada) responde à b7-auth sem sessão; a do esboço tem a guarda
-- "p_id = auth.uid() ou admin" e daria {} sem sessão. Aqui a _base lê perfis direto, sem guarda: sem sessão e dentro
-- do agencias_dono ela não acharia o perfil da parceira.
create or replace function public._modulos_niveis_base(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_object_agg(m, 3)
                      from public.perfis p join public.agencias a on a.id = p.agencia_id,
                           unnest(coalesce(a.modulos, array['clientes'])) m
                     where p.id = p_id and p.eh_admin), '{}'::jsonb)
$$;

-- cron acessos-vencidos (zzz322): expira o acesso cedido sem sessão, inclusive o de alguém da equipe da parceira.
-- No esboço são stubs invoker; aqui as definições reais (definer). _acesso_notificar (só no banco real) — aqui lê
-- perfis como lá (avisa o destinatário que existir): dentro do agencias_dono sem sessão não acharia o da parceira.
create or replace function public._acesso_notificar(p_dest uuid, p_tipo text, p_titulo text, p_msg text, p_link text, p_pedido uuid, p_dados jsonb)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  insert into public.notificacoes (destinatario_id, evento_id, tipo, titulo, mensagem, link, dados)
  select p.id, gen_random_uuid(), p_tipo, p_titulo, p_msg, p_link, coalesce(p_dados, '{}') from public.perfis p where p.id = p_dest;
end $$;
revoke execute on function public._acesso_notificar(uuid, text, text, text, text, uuid, jsonb) from public, anon, authenticated;
create or replace function public._acesso_desfazer(p_id uuid, p_estado text, p_motivo text, p_quem uuid)
returns void language plpgsql security definer set search_path to 'public' as $$
declare pd public.acesso_pedidos; rot text; alvo public.perfis;
begin
  select * into pd from public.acesso_pedidos where id = p_id for update;
  if pd.id is null or pd.estado <> 'aprovado' then return; end if;
  select * into alvo from public.perfis where id = pd.perfil_id;
  select rotulo into rot from public.modulos where id = pd.modulo;
  if coalesce(pd.antes_efeito, 'padrao') = 'padrao' then
    delete from public.perfil_modulos where perfil_id = pd.perfil_id and modulo = pd.modulo;
  else
    update public.perfil_modulos set efeito = pd.antes_efeito, nivel = pd.antes_nivel, alterado_por = p_quem, alterado_em = now()
     where perfil_id = pd.perfil_id and modulo = pd.modulo;
  end if;
  update public.acesso_pedidos set estado = p_estado, revogado_em = now(), revogado_por = p_quem where id = p_id;
  insert into public.auditoria(autor_id, acao, alvo_tipo, alvo_id, alvo_descricao, detalhe)
    values (p_quem, 'acesso_cedido_expirou', 'perfil', pd.perfil_id, alvo.nome, jsonb_build_object('modulo', pd.modulo));
  perform public._acesso_notificar(pd.perfil_id, 'acesso.respondido', 'Acesso temporário encerrado',
    'O acesso em ' || coalesce(rot, pd.modulo) || ' chegou ao fim do prazo.', '#/', pd.id, jsonb_build_object('pedido_id', pd.id));
end $$;
revoke execute on function public._acesso_desfazer(uuid, text, text, uuid) from public, anon, authenticated;
create or replace function public.acesso_expirar_vencidos()
returns int language plpgsql security definer set search_path to 'public' as $$
declare r record; n int := 0;
begin
  for r in select id from public.acesso_pedidos where estado = 'aprovado' and expira_em is not null and expira_em <= now() loop
    perform public._acesso_desfazer(r.id, 'expirado', null, null); n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.acesso_expirar_vencidos() from public, anon, authenticated;

-- triagem da verificação (dono.dinamicas): função "da B7" com execute dinâmico e uma que cita net.
create function public.zz_dinamica() returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  execute 'select count(*) from public.produtos' into n;
  return n;
end $$;
revoke all on function public.zz_dinamica() from public, anon, authenticated;
create function public.zz_cita_net() returns text language sql stable security definer set search_path = public
as $$ select 'net.http_post'::text $$;
revoke all on function public.zz_cita_net() from public, anon, authenticated;

-- auth.*: o agencias_dono não tem USAGE em auth (como no banco real — esbocos-auth.sql desfaz o grant). Quem cita auth.
-- fica do postgres ('usa auth.*'), e quem chama uma INVOKER que cita também; quem chama uma security definer que cita, não.
create function public.zz_usa_auth() returns uuid language sql stable security definer set search_path = public
as $$ select auth.uid() where exists (select 1 from auth.sessions) or true $$;
-- só auth.uid(): troca conferida por public.agencias_uid() e vira do agencias_dono
create function public.zz_so_uid() returns uuid language plpgsql stable security definer set search_path = public
as $$ begin return coalesce(auth.uid(), "auth".uid()); end $$;
create function public.zz_ajuda_auth() returns uuid language sql stable set search_path = public as $$ select auth.uid() $$;
create function public.zz_chama_ajuda_auth() returns uuid language sql stable security definer set search_path = public
as $$ select public.zz_ajuda_auth() $$;
create function public.zz_chama_usa_auth() returns uuid language sql stable security definer set search_path = public
as $$ select public.zz_usa_auth() $$;
create function public.zz_usa_uid() returns uuid language sql stable security definer set search_path = public
as $$ select public.agencias_uid() $$;
revoke all on function public.zz_usa_auth(), public.zz_chama_ajuda_auth(), public.zz_chama_usa_auth(), public.zz_usa_uid(), public.zz_so_uid()
  from public, anon, authenticated;
-- auth.uid() em literal ou depois de execute/format (SQL dinâmico): não é trocada (motivo próprio); só em comentário, é
create function public.zz_uid_literal() returns uuid language plpgsql stable security definer set search_path = public
as $$ declare u uuid; begin execute 'select auth.uid()' into u; return u; end $$;
create function public.zz_uid_format() returns text language plpgsql stable security definer set search_path = public
as $$ begin return format('%L', auth.uid()); end $$;
create function public.zz_uid_comentario() returns uuid language plpgsql stable security definer set search_path = public
as $$ begin /* execute 'auth.uid()' */ return auth.uid(); -- format(auth.uid())
end $$;
-- dono que não é postgres nem agencias_dono: a troca não mexe
create role zz_outro_dono nologin;
grant create on schema public to zz_outro_dono;
create function public.zz_uid_outro_dono() returns uuid language sql stable security definer set search_path = public
as $$ select auth.uid() $$;
alter function public.zz_uid_outro_dono() owner to zz_outro_dono;
revoke all on function public.zz_uid_literal(), public.zz_uid_format(), public.zz_uid_comentario(), public.zz_uid_outro_dono()
  from public, anon, authenticated;

-- ===== a zzz409 de novo (no banco real: a próxima aplicação acha estas funções do postgres) =====
-- As "da B7" acima são security definer sem a guarda da zzz399 (no banco real teriam a guarda): a seção 0 da zzz409
-- poria a guarda nelas e a parceira levaria 42501 em vez de chegar à camada que estes testes provam. Depois de cada \i,
-- pg_temp.sem_guarda_de_novo() tira a linha exata que a seção 0 pôs nas que estavam sem (o resto do teste fica igual).
create temp table sem_guarda_antes as
  select p.oid from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname like 'zz\_%' and p.prosecdef
     and position('/* agencias */' in p.prosrc) = 0;
create or replace function pg_temp.sem_guarda_de_novo() returns int language plpgsql as $f$
declare r record; n int := 0;
begin
  for r in select s.oid, pg_get_functiondef(s.oid) as def from sem_guarda_antes s
            where position('/* agencias */' in (select prosrc from pg_proc where oid = s.oid)) > 0 loop
    execute replace(replace(r.def, E'select public.exige_nao_parceira(); /* agencias */\n', ''),
                    E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n', '');
    n := n + 1;
  end loop;
  return n;
end $f$;
\i supabase/sql/zzz409_agencias_dono.sql
do $$ begin
  assert (select json_array_length((current_setting('zzz409.novos')::json) -> 'protegidas')) = pg_temp.sem_guarda_de_novo(),
    'a seção 0 guardou só as "da B7" sem guarda, e elas voltaram a ficar sem';
end $$;

-- ===== auth.*: do postgres quem cita (ou chama invoker que cita); o resto do agencias_dono, que lê o uid por agencias_uid() =====
do $$ begin
  assert not has_schema_privilege('agencias_dono', 'auth', 'USAGE'), 'auth: agencias_dono sem USAGE em auth';
  assert pg_temp.dono('public.zz_usa_auth()') = 'postgres' and pg_temp.dono('public.zz_chama_ajuda_auth()') = 'postgres',
    'auth: quem cita auth. (direto ou por invoker) fica do postgres';
  assert (select motivo from agencias_funcoes_dono_postgres where funcao = 'public.zz_usa_auth()'::regprocedure) = 'usa auth.*'
     and (select motivo from agencias_funcoes_dono_postgres where funcao = 'public.zz_chama_ajuda_auth()'::regprocedure) = 'usa auth.*',
    'auth: motivo usa auth.*';
  assert pg_temp.dono('public.zz_chama_usa_auth()') = 'agencias_dono', 'auth: quem chama uma definer que cita auth. não é arrastado';
  assert pg_temp.dono('public.zz_usa_uid()') = 'agencias_dono', 'auth: quem usa agencias_uid() é do agencias_dono';
  assert pg_temp.dono('public.zz_so_uid()') = 'agencias_dono'
     and (select prosrc from pg_proc where oid = 'public.zz_so_uid()'::regprocedure)
         = ' begin return coalesce((select public.agencias_uid()), (select public.agencias_uid())); end ', 'auth: só auth.uid() é trocada e fica do agencias_dono';
  assert (select prosrc from pg_proc where oid = 'public.zz_ajuda_auth()'::regprocedure) = ' select auth.uid() ',
    'auth: invoker não é trocada';
  assert pg_temp.dono('public.zz_uid_literal()') = 'postgres' and pg_temp.dono('public.zz_uid_format()') = 'postgres'
     and (select count(*) from agencias_funcoes_dono_postgres
           where funcao in ('public.zz_uid_literal()'::regprocedure, 'public.zz_uid_format()'::regprocedure)
             and motivo = 'usa auth.* (auth.uid() em texto ou perto de execute/format)') = 2
     and position('auth.uid()' in (select prosrc from pg_proc where oid = 'public.zz_uid_literal()'::regprocedure)) > 0
     and position('auth.uid()' in (select prosrc from pg_proc where oid = 'public.zz_uid_format()'::regprocedure)) > 0,
    'auth: auth.uid() em literal ou perto de execute/format não é trocada (motivo próprio)';
  assert pg_temp.dono('public.zz_uid_comentario()') = 'agencias_dono'
     and position('return (select public.agencias_uid());' in (select prosrc from pg_proc where oid = 'public.zz_uid_comentario()'::regprocedure)) > 0,
    'auth: execute/format/literal só em comentário não impedem a troca';
  assert pg_temp.dono('public.zz_uid_outro_dono()') = 'zz_outro_dono'
     and (select prosrc from pg_proc where oid = 'public.zz_uid_outro_dono()'::regprocedure) = ' select auth.uid() ',
    'auth: a troca só mexe em função do postgres ou do agencias_dono';
  assert pg_temp.dono('public.agencias_uid()') = 'postgres'
     and (select prosecdef from pg_proc where oid = 'public.agencias_uid()'::regprocedure)
     and (select motivo from agencias_funcoes_dono_postgres where funcao = 'public.agencias_uid()'::regprocedure) like 'lê auth.uid()%',
    'auth: agencias_uid do postgres, security definer, nas exceções';
  assert has_function_privilege('agencias_dono', 'public.agencias_uid()', 'execute')
     and not has_function_privilege('authenticated', 'public.agencias_uid()', 'execute')
     and not has_function_privilege('anon', 'public.agencias_uid()', 'execute'), 'auth: só o agencias_dono executa agencias_uid';
  -- (chamadas pelo postgres: dentro delas o current_user é o agencias_dono)
  perform pg_temp.sou('00000000-0000-0000-0000-0000000404b1');
  assert public.zz_usa_uid() = '00000000-0000-0000-0000-0000000404b1'::uuid,
    'auth: dentro do agencias_dono, agencias_uid() devolve o usuário da sessão';
  assert public.zz_chama_usa_auth() = '00000000-0000-0000-0000-0000000404b1'::uuid,
    'auth: a definer do postgres chamada de dentro do agencias_dono lê auth.uid()';
  assert public.zz_so_uid() = '00000000-0000-0000-0000-0000000404b1'::uuid, 'auth: a trocada lê o usuário';
  perform pg_temp.sou(null);
  assert public.zz_usa_uid() is null, 'auth: sem sessão, agencias_uid() é nulo';
end $$;

-- ===== b7-auth: resolver_login, ponte_usar e modulos_niveis continuam do postgres e enxergam toda agência sem sessão =====
do $$
declare f text; r text; mods text[]; ks text[];
begin
  foreach f in array array['public.resolver_login(text)', 'public.ponte_usar(uuid, uuid)', 'public.modulos_niveis(uuid)',
                           'public._modulos_niveis_base(uuid)'] loop
    assert pg_temp.dono(f::regprocedure) = 'postgres', format('b7-auth: %s continua do postgres', f);
    assert exists (select 1 from agencias_funcoes_dono_postgres e where e.funcao = f::regprocedure), format('b7-auth: %s nas exceções', f);
  end loop;
  assert (select motivo from agencias_funcoes_dono_postgres where funcao = 'public.resolver_login(text)'::regprocedure)
         = 'chamada sem sessão pela b7-auth (service role), precisa enxergar todas as agências', 'b7-auth: motivo';
  r := pg_temp.sem_sessao($q$select perfil_id::text from public.resolver_login('E3_PA')$q$);
  assert r = '00000000-0000-0000-0000-0000000404b1', 'b7-auth: resolver_login acha o usuário da parceira sem sessão: ' || r;
  r := pg_temp.sem_sessao($q$select perfil_id::text from public.resolver_login('e3_ab')$q$);
  assert r = '00000000-0000-0000-0000-0000000404a1', 'b7-auth: resolver_login acha o usuário da B7 sem sessão: ' || r;
  r := pg_temp.sem_sessao($q$select public.modulos_niveis('00000000-0000-0000-0000-0000000404b1')::text$q$);
  assert r not like 'ERRO:%' and r <> '(nulo)', 'b7-auth: modulos_niveis da parceira sem sessão: ' || r;
  select modulos into mods from agencias where id = '00000000-0000-0000-0000-0000000404aa';
  select coalesce(array_agg(k), '{}') into ks from jsonb_object_keys(r::jsonb) k;
  assert cardinality(ks) > 0, 'b7-auth: modulos_niveis da parceira sem sessão vazio: ' || r;
  assert mods is null or ks <@ mods, 'b7-auth: modulos_niveis fora dos módulos da agência: ' || r;
end $$;

-- ===== cron acessos-vencidos: o acesso cedido vencido da parceira (e o da B7) é desfeito sem sessão =====
insert into modulos (id, rotulo) values ('zz_mod_404', 'Módulo 404') on conflict do nothing;
insert into perfil_modulos (perfil_id, modulo, efeito, nivel) values
  ('00000000-0000-0000-0000-0000000404b1', 'zz_mod_404', 'permitir', 'editar'),
  ('00000000-0000-0000-0000-0000000404a1', 'zz_mod_404', 'permitir', 'editar');
insert into acesso_pedidos (id, perfil_id, modulo, nivel, nivel_dado, estado, expira_em, antes_efeito) values
  ('00000000-0000-0000-0000-0000000404e1', '00000000-0000-0000-0000-0000000404b1', 'zz_mod_404', 'editar', 'editar', 'aprovado',
   now() - interval '1 hour', 'padrao'),
  ('00000000-0000-0000-0000-0000000404e2', '00000000-0000-0000-0000-0000000404a1', 'zz_mod_404', 'editar', 'editar', 'aprovado',
   now() - interval '1 hour', 'padrao');
do $$
declare f text; r text;
begin
  foreach f in array array['public.acesso_expirar_vencidos()', 'public._acesso_desfazer(uuid, text, text, uuid)',
                           'public._acesso_notificar(uuid, text, text, text, text, uuid, jsonb)'] loop
    assert pg_temp.dono(f::regprocedure) = 'postgres', format('acessos-vencidos: %s continua do postgres', f);
    assert (select motivo from agencias_funcoes_dono_postgres where funcao = f::regprocedure)
           = 'rotina sem sessão que precisa de todas as agências', format('acessos-vencidos: motivo de %s', f);
  end loop;
  r := pg_temp.sem_sessao('select public.acesso_expirar_vencidos()::text');
  assert r = '2', 'acessos-vencidos: expira os dois sem sessão: ' || r;
  assert (select estado from acesso_pedidos where id = '00000000-0000-0000-0000-0000000404e1') = 'expirado',
    'acessos-vencidos: o pedido da parceira expirou';
  assert not exists (select 1 from perfil_modulos where perfil_id = '00000000-0000-0000-0000-0000000404b1' and modulo = 'zz_mod_404'),
    'acessos-vencidos: o acesso da parceira foi desfeito';
  assert exists (select 1 from notificacoes where destinatario_id = '00000000-0000-0000-0000-0000000404b1' and tipo = 'acesso.respondido'),
    'acessos-vencidos: a parceira é avisada';
  assert (select alvo_descricao from auditoria where alvo_id = '00000000-0000-0000-0000-0000000404b1' and acao = 'acesso_cedido_expirou')
         = 'Admin P dono', 'acessos-vencidos: acha o perfil da parceira';
  -- B7 igual
  assert (select estado from acesso_pedidos where id = '00000000-0000-0000-0000-0000000404e2') = 'expirado'
     and not exists (select 1 from perfil_modulos where perfil_id = '00000000-0000-0000-0000-0000000404a1' and modulo = 'zz_mod_404')
     and exists (select 1 from notificacoes where destinatario_id = '00000000-0000-0000-0000-0000000404a1' and tipo = 'acesso.respondido'),
    'acessos-vencidos: o da B7 expira como antes';
end $$;

-- ===== a) como admin da B7: tem cb, não tem cp =====
do $$
declare r text := pg_temp.chamar('00000000-0000-0000-0000-0000000404a1', 'select public.zz_lista_clientes()::text');
begin
  assert r not like 'ERRO:%', 'a) não devia falhar: ' || r;
  assert r like '%Cliente B7 dono 404%', 'a) admin B7 vê cb: ' || r;
  assert r not like '%zzmarca-cp-404%', 'a) admin B7 não vê cp: ' || r;
  -- B7 idêntica: o que ela via antes, menos o que é de parceira
  assert r = (select array_agg(nome::text order by nome)::text from clientes where agencia_id = '00000000-0000-0000-0000-0000000000b7'),
    'a) admin B7 vê exatamente os clientes da B7';
end $$;

-- ===== b) como admin de P: tem cp, não tem cb =====
do $$
declare r text := pg_temp.chamar('00000000-0000-0000-0000-0000000404b1', 'select public.zz_lista_clientes()::text');
begin
  assert r = '{zzmarca-cp-404}', 'b) admin P vê só cp: ' || r;
end $$;

-- portal: dentro do agencias_dono, só os clientes da agência dele (fora dele, lendo a tabela direto, como hoje: livre);
-- anon (site), sem sessão, passa a ver só a B7
do $$
declare po text := pg_temp.chamar('00000000-0000-0000-0000-0000000404c1', 'select public.zz_lista_clientes()::text');
        pp text := pg_temp.chamar('00000000-0000-0000-0000-0000000404b2', 'select public.zz_lista_clientes()::text');
        an text := pg_temp.chamar(null, 'select public.zz_lista_clientes()::text');
begin
  assert (select a.po from antes a) like '%zzmarca-cp-404%', 'antes: o portal da B7 via a parceira pela função do postgres';
  assert po like '%Cliente B7 dono 404%' and po not like '%zzmarca-cp-404%', 'portal da B7 não vê cliente da parceira: ' || po;
  assert pp = '{zzmarca-cp-404}', 'portal da parceira vê só a agência dela: ' || pp;
  -- (a camada só: as permissivas do esboço como using (true) — veja esbocos-agencias-portal.sql)
  perform set_config('esboco.portal_livre', 'on', false);
  assert pg_temp.chamar('00000000-0000-0000-0000-0000000404c1',
           $q$select count(*)::text from public.clientes where id = '00000000-0000-0000-0000-0000000404c9'$q$) = '1',
    'portal fora do agencias_dono: como hoje (livre)';
  perform set_config('esboco.portal_livre', '', false);
  assert an not like '%zzmarca-cp-404%' and an like '%Cliente B7 dono 404%', 'anon (site) só vê a B7: ' || an;
end $$;

-- views de dono (zzz398) lidas de dentro do agencias_dono: sem sessão e portal = a própria agência
do $$
declare d text := pg_get_viewdef('public.conteudos_portal'::regclass); r text;
begin
  assert position('/* agencias dono */' in d) > 0 and position('/* agencias */' in d) > 0, 'conteudos_portal com as duas camadas';
  r := pg_temp.sem_sessao('select public.zz_conteudos_portal()');
  assert position('404cb' in r) > 0 and position('404c9' in r) = 0, 'view de dono, sem sessão, dentro do agencias_dono: só a B7: ' || r;
  perform pg_temp.sou('00000000-0000-0000-0000-0000000404c1');
  r := public.zz_conteudos_portal();
  assert position('404cb' in r) > 0 and position('404c9' in r) = 0, 'view de dono, portal da B7: só a B7: ' || r;
  perform pg_temp.sou('00000000-0000-0000-0000-0000000404b2');
  assert public.zz_conteudos_portal() = '00000000-0000-0000-0000-0000000404c9', 'view de dono, portal da parceira: só ela';
  perform pg_temp.sou(null);
  -- fora do agencias_dono, a view é como era (sem sessão: livre)
  assert (select count(*) from conteudos_portal where client_id in ('00000000-0000-0000-0000-0000000404c9', '00000000-0000-0000-0000-0000000404cb')) = 2,
    'view fora do agencias_dono: como antes';
end $$;

-- ===== c) rotina agendada sem sessão: conta só as linhas da B7 (o current_user da política é o dono da função) =====
do $$
declare r text := pg_temp.sem_sessao('select public.zz_cron_conta()::text');
begin
  assert r not like 'ERRO:%', 'c) não devia falhar: ' || r;
  assert r::bigint = (select count(*) from produtos p where not exists (
           select 1 from clientes c where c.id = p.client_id and c.agencia_id <> '00000000-0000-0000-0000-0000000000b7')),
    'c) cron conta só B7 (+ nulos/órfãos): ' || r;
  assert r::bigint = (select cron from antes)::bigint - 1, 'c) só a linha de cp saiu da conta';
  -- a mesma consulta fora da função (postgres, sem sessão) vê tudo: quem corta é o dono da função, não a sessão
  assert pg_temp.sem_sessao('select count(*)::text from public.produtos')::bigint = (select cron from antes)::bigint,
    'c) fora da função o postgres vê tudo';
  assert pg_temp.sem_sessao('select public.zz_quem()') = 'agencias_dono', 'c) current_user dentro da função é o dono';
  perform pg_temp.sou('00000000-0000-0000-0000-0000000404a1');
  assert public.zz_quem() = 'agencias_dono', 'c) current_user dentro da função é o dono (com sessão)';
  perform pg_temp.sou(null);
end $$;

-- ===== perfis dentro do agencias_dono: sem sessão só a equipe da B7; com sessão, a própria agência =====
do $$
declare r text;
begin
  r := pg_temp.sem_sessao('select public.zz_lista_perfis()');
  assert r = 'e3_ab,e3_po', 'perfis, agencias_dono sem sessão: só a B7: ' || r;
  perform pg_temp.sou('00000000-0000-0000-0000-0000000404a1');
  r := public.zz_lista_perfis();
  assert r = 'e3_ab,e3_po', 'perfis, admin B7: só a B7: ' || r;
  perform pg_temp.sou('00000000-0000-0000-0000-0000000404b1');
  r := public.zz_lista_perfis();
  assert r = 'e3_pa,e3_pp', 'perfis, admin P: só a P: ' || r;
  perform pg_temp.sou(null);
  -- fora do agencias_dono, sem sessão: como hoje (todos)
  assert (select string_agg(username, ',' order by username) from perfis where username like 'e3\_%') = 'e3_ab,e3_pa,e3_po,e3_pp',
    'perfis fora do agencias_dono: como antes';
  assert pg_temp.dono('public.zz_lista_perfis()') = 'agencias_dono', 'zz_lista_perfis do agencias_dono';
end $$;

-- ===== d) donos: as funções "da B7" são do agencias_dono; ajudantes/fecho continuam do postgres =====
do $$
declare f text;
begin
  assert pg_temp.dono('public.zz_lista_clientes()') = 'agencias_dono', 'd) zz_lista_clientes do agencias_dono';
  assert pg_temp.dono('public.zz_cron_conta()') = 'agencias_dono', 'd) zz_cron_conta do agencias_dono';
  assert pg_temp.dono('public._site_avatar_segue_logo()') = 'agencias_dono', 'd) gatilho do agencias_dono';
  assert pg_temp.dono('public._clientes_separar_interno()') = 'agencias_dono', 'd) gatilho separar_interno do agencias_dono';
  foreach f in array array['public.minha_agencia()', 'public.sou_parceira()', 'public.agencia_livre()', 'public.clientes_da_minha_agencia()',
                           'public.cliente_orfao(uuid)', 'public.clientes_b7()', 'public.exige_nao_parceira()', 'public.meu_papel()',
                           'public.sou_admin_pleno()', 'public.agencias_listar()', 'public.minha_agencia_info()', 'public.modulos_efetivos(uuid)',
                           'public._modulos_efetivos_base(uuid)', 'public.minhas_acoes()', 'public.auth_encerrar_sessoes(uuid[])'] loop
    assert pg_temp.dono(f::regprocedure) = 'postgres', format('d) %s continua do postgres', f);
    assert exists (select 1 from agencias_funcoes_dono_postgres e where e.funcao = f::regprocedure), format('d) %s nas exceções', f);
  end loop;
  assert (select motivo from agencias_funcoes_dono_postgres where funcao = 'public.minha_agencia()'::regprocedure) = 'fecho das políticas',
    'd) motivo do fecho';
  assert (select motivo from agencias_funcoes_dono_postgres where funcao = 'public.agencias_listar()'::regprocedure) = 'enxerga todas as agências',
    'd) motivo de quem enxerga as agências';
  assert (select format_type(atttypid, null) from pg_attribute
           where attrelid = 'public.agencias_funcoes_dono_postgres'::regclass and attname = 'funcao') = 'regprocedure', 'd) exceção por regprocedure';
  -- relação fora de public com RLS: direto e pelo fecho de chamadas (via invoker)
  assert pg_temp.dono('public.zz_le_fora()') = 'postgres' and pg_temp.dono('public.zz_chama_ajuda()') = 'postgres',
    'd) quem cita relação com RLS fora de public fica do postgres';
  assert (select motivo from agencias_funcoes_dono_postgres where funcao = 'public.zz_le_fora()'::regprocedure)
           = 'cita relação fora de public com RLS ativo'
     and (select motivo from agencias_funcoes_dono_postgres where funcao = 'public.zz_chama_ajuda()'::regprocedure)
           = 'cita relação fora de public com RLS ativo', 'd) motivo da relação fora de public';
  assert pg_temp.dono('public.zz_ajuda_fora()') = 'postgres', 'd) a invoker não muda de dono';
  -- nenhuma security definer de public do postgres fora das exceções (e das liberadas sem guarda)
  assert not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef
                        and p.proowner = 'postgres'::regrole
                        and not exists (select 1 from agencias_funcoes_dono_postgres e where e.funcao = p.oid)
                        and not exists (select 1 from agencias_funcoes_sem_guarda a where to_regprocedure(a.assinatura) = p.oid)),
    'd) toda security definer do postgres está nas exceções';
  -- o papel: sem login, sem bypassrls, sem herança, membro de ninguém; o postgres é membro (troca de dono, cron)
  assert (select not rolcanlogin and not rolbypassrls and not rolinherit and not rolsuper from pg_roles where rolname = 'agencias_dono'),
    'd) atributos do agencias_dono';
  assert not exists (select 1 from pg_auth_members m where m.member = 'agencias_dono'::regrole), 'd) agencias_dono não é membro de nenhum papel';
  assert pg_has_role('postgres', 'agencias_dono', 'member'), 'd) postgres é membro do agencias_dono';
  -- as tabelas de controle: só do dono (RLS, sem grants, sem a permissiva do agencias_dono)
  assert not has_table_privilege('authenticated', 'public.agencias_funcoes_dono_postgres', 'select')
     and not has_table_privilege('agencias_dono', 'public.agencias_funcoes_dono_postgres', 'select')
     and not has_table_privilege('agencias_dono', 'public.agencias_funcoes_marcador', 'select'), 'd) tabelas de controle sem grants';
  -- privilégios: o que o postgres tem e pode conceder (aqui, tudo)
  assert has_table_privilege('agencias_dono', 'public.produtos', 'select, insert, update, delete')
     and has_table_privilege('agencias_dono', 'public.zz_auditoria', 'insert')
     and has_sequence_privilege('agencias_dono', 'public.zz_auditoria_id_seq', 'usage'), 'd) privilégios do agencias_dono';
  assert has_function_privilege('agencias_dono', 'public.agencia_livre()', 'execute')
     and has_function_privilege('agencias_dono', 'public.clientes_da_minha_agencia()', 'execute'), 'd) executa os ajudantes da camada';
  assert not exists (select 1 from public.agencias_dono_negados() where esquema <> 'auth'), 'd) aqui (superusuário) só auth é negado';
  assert exists (select 1 from public.agencias_dono_negados() where tipo = 'esquema' and esquema = 'auth'), 'd) USAGE em auth negado';
  -- clientes_b7(): invoker (qualquer um que avalie a camada precisa poder iniciá-la); pela /rpc, só o que já lê
  assert not (select prosecdef from pg_proc where oid = 'public.clientes_b7()'::regprocedure), 'd) clientes_b7 é invoker';
  assert pg_temp.chamar('00000000-0000-0000-0000-0000000404b1', 'select count(*)::text from public.clientes_b7()') = '0',
    'd) parceira não lista clientes da B7 por clientes_b7()';
  -- marcador: as sem argumento e as de data/mês (com a chamada pronta)
  assert exists (select 1 from agencias_funcoes_marcador where funcao = 'public.zz_lista_clientes()'::regprocedure
                    and chamada = 'public.zz_lista_clientes()'), 'd) zz_lista_clientes no marcador';
end $$;

-- ===== idempotente: rodar de novo não muda nada =====
create temp table excecoes_1 as select funcao::oid, motivo from agencias_funcoes_dono_postgres;
create temp table politicas_1 as select polrelid, polname, pg_get_expr(polqual, polrelid) as q from pg_policy;
\i supabase/sql/zzz409_agencias_dono.sql
select pg_temp.sem_guarda_de_novo() > 0 as tirou_guarda_de_novo;
do $$ begin
  assert not exists ((select funcao::oid, motivo from agencias_funcoes_dono_postgres) except (select * from excecoes_1))
     and not exists ((select * from excecoes_1) except (select funcao::oid, motivo from agencias_funcoes_dono_postgres)), 'idempotente: exceções';
  assert not exists ((select polrelid, polname, pg_get_expr(polqual, polrelid) from pg_policy) except (select * from politicas_1))
     and not exists ((select * from politicas_1) except (select polrelid, polname, pg_get_expr(polqual, polrelid) from pg_policy)),
    'idempotente: políticas';
  assert (select count(*) from pg_trigger where tgname = 'clientes_site_avatar') = 1, 'idempotente: um gatilho só';
end $$;
-- tabela nova (do postgres, em public) depois da zzz409: o agencias_dono já recebe os privilégios (default privileges)
create table public.zz_depois (id bigserial primary key, n int);
do $$ begin
  assert has_table_privilege('agencias_dono', 'public.zz_depois', 'select, insert, update, delete')
     and has_sequence_privilege('agencias_dono', 'public.zz_depois_id_seq', 'usage'), 'tabela nova: privilégios padrão do agencias_dono';
end $$;
drop table public.zz_depois;

-- ===== h) site: o logo do cliente da parceira não muda site_itens; o da B7 muda como antes =====
do $$
declare d text := (select pg_get_triggerdef(oid) from pg_trigger where tgname = 'clientes_site_avatar');
begin
  assert d ~ 'WHEN \(\(new\.agencia_id = ''00000000-0000-0000-0000-0000000000b7''::uuid\)\)', 'h) WHEN no gatilho: ' || d;
  assert d ~ 'AFTER UPDATE OF logo_url, nome ON public\.clientes FOR EACH ROW', 'h) mesmos eventos: ' || d;
end $$;
do $$
declare r text;
begin
  -- sem sessão (service_role, rotina): o pior caso — sem o WHEN, o gatilho do agencias_dono sem sessão passaria na camada
  -- de site_itens (tabela sem cliente: "não sou parceira") e mudaria o site da B7
  r := pg_temp.sem_sessao($q$update public.clientes set logo_url = 'novo-cp' where id = '00000000-0000-0000-0000-0000000404c9' returning 'ok'$q$);
  assert r = 'ok', 'h) update sem sessão do logo de cp: ' || r;
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000404b1',
    $q$update public.clientes set logo_url = 'novo-cp-2' where id = '00000000-0000-0000-0000-0000000404c9' returning 'ok'$q$);
  assert r = 'ok', 'h) update do logo de cp pela parceira: ' || r;
  r := pg_temp.sem_sessao($q$update public.clientes set logo_url = 'novo-cb' where id = '00000000-0000-0000-0000-0000000404cb' returning 'ok'$q$);
  assert r = 'ok', 'h) update sem sessão do logo de cb: ' || r;
end $$;
do $$ begin
  assert (select logo_url from clientes where id = '00000000-0000-0000-0000-0000000404c9') = 'novo-cp-2', 'h) o logo de cp mudou';
  assert (select avatar_url from site_itens where cliente_nome = 'zzmarca-cp-404') = 'antigo-cp', 'h) site_itens de cp não mudou';
  assert (select avatar_url from site_itens where cliente_nome = 'Cliente B7 dono 404') = 'novo-cb', 'h) site_itens de cb segue o logo (B7 igual)';
end $$;

-- ===== gatilhos com o dono novo: falha fechada, não vazamento =====
do $$
declare r text;
begin
  -- B7 igual: o admin da B7 cria cliente (observacoes padrão '' vai para clientes_interno) e audita produto
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000404a1',
    $q$insert into public.clientes (id, nome, observacoes) values ('00000000-0000-0000-0000-0000000404d1', 'B7 nova', 'nota b7') returning 'ok'$q$);
  assert r = 'ok', 'B7 cria cliente com o gatilho de clientes_interno: ' || r;
  assert (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000404d1') = 'nota b7', 'B7: clientes_interno gravado';
  assert (select agencia_id from clientes where id = '00000000-0000-0000-0000-0000000404d1') = '00000000-0000-0000-0000-0000000000b7',
    'B7: cliente novo (com sessão) na B7';
  -- sem sessão (postgres, como uma rotina ou o SQL Editor): também funciona e cai na B7, com o gatilho do agencias_dono
  r := pg_temp.sem_sessao($q$insert into public.clientes (id, nome, observacoes) values ('00000000-0000-0000-0000-0000000404d3', 'B7 sem sessão', 'nota s') returning 'ok'$q$);
  assert r = 'ok', 'sem sessão: cria cliente com o gatilho de clientes_interno: ' || r;
  assert (select agencia_id from clientes where id = '00000000-0000-0000-0000-0000000404d3') = '00000000-0000-0000-0000-0000000000b7'
     and (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000404d3') = 'nota s',
    'sem sessão: cliente na B7 e clientes_interno gravado';
  assert pg_temp.dono('public._clientes_separar_interno()') = 'agencias_dono', 'com o gatilho do agencias_dono';
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000404a1',
    $q$insert into public.produtos (client_id, nome) values ('00000000-0000-0000-0000-0000000404cb', 'b7 audita') returning 'ok'$q$);
  assert r = 'ok' and exists (select 1 from zz_auditoria), 'B7: gatilho de auditoria grava: ' || r;

  -- _clientes_separar_interno, parceira, UPDATE do próprio cliente: funciona (clientes_interno é tabela com cliente e cp é dela)
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000404b1',
    $q$update public.clientes set observacoes = 'nota p' where id = '00000000-0000-0000-0000-0000000404c9' returning 'ok'$q$);
  assert r = 'ok', 'parceira: update do próprio cliente com o gatilho de clientes_interno funciona: ' || r;
  assert (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000404c9') = 'nota p', 'parceira: clientes_interno dela';
  -- _clientes_separar_interno, parceira, INSERT de cliente: FALHA FECHADA (42501). O gatilho é BEFORE INSERT: grava
  -- clientes_interno com o id novo antes de a linha de clientes existir, e para a parceira um client_id que ainda não é
  -- cliente dela não passa na camada (observacoes e whatsapp_grupo têm padrão '', então TODO insert da parceira cai aqui)
  -- (é o estado que a zzz409 deixa; a zzz410 devolve o gatilho ao postgres com guarda: agencias-etapa3-clientes.test.sql)
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000404b1',
    $q$insert into public.clientes (id, nome, agencia_id) values ('00000000-0000-0000-0000-0000000404d2', 'P nova', '00000000-0000-0000-0000-0000000404aa') returning 'ok'$q$);
  assert r like 'ERRO:42501:%', 'parceira: insert de cliente cai no gatilho de clientes_interno (42501): ' || r;
  -- ... e é o que impede o vazamento de escrita: com o gatilho do postgres, um insert com o id de um cliente da B7 e
  -- "on conflict do nothing" reescreveria o clientes_interno da B7 (o gatilho BEFORE roda antes do conflito)
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000404b1',
    $q$insert into public.clientes (id, nome, agencia_id, observacoes) values ('00000000-0000-0000-0000-0000000404d1', 'x', '00000000-0000-0000-0000-0000000404aa', 'sobrescrito')
       on conflict do nothing returning 'ok'$q$);
  assert r like 'ERRO:42501:%', 'parceira: não reescreve clientes_interno da B7 pelo gatilho: ' || r;
  assert (select observacoes from clientes_interno where client_id = '00000000-0000-0000-0000-0000000404d1') = 'nota b7', 'clientes_interno da B7 intacto';
  -- gatilho que grava numa tabela fechada para a parceira (auditoria sem cliente): o insert dela falha, nada vaza
  r := pg_temp.chamar('00000000-0000-0000-0000-0000000404b1',
    $q$insert into public.produtos (client_id, nome) values ('00000000-0000-0000-0000-0000000404c9', 'p audita') returning 'ok'$q$);
  assert r like 'ERRO:42501:%', 'parceira: gatilho que grava em tabela fechada falha fechado (42501): ' || r;
  assert not exists (select 1 from produtos where nome = 'p audita'), 'parceira: nada gravado';
end $$;

-- o estado acima é o de antes da zzz410 (este teste recria _clientes_separar_interno sem a guarda da zzz410, e a
-- zzz409 o deu ao agencias_dono: a parceira não cria cliente). A verificação (zzz412) cobra a etapa 3 inteira (a
-- parceira cria cliente na agência dela): a zzz410 vem de novo, como no ensaio e no aplicador (em ordem)
\i supabase/sql/zzz410_agencias_clientes.sql

-- ===== e) agencias_verificar() dá ok =====
-- zz_lista_clientes, executável por authenticated e sem a linha de guarda, seria "sem guarda" (zzz401). Pô-la em
-- agencias_funcoes_sem_guarda a tornaria "liberada" — e liberada fica do postgres (a próxima zzz409 a devolveria, e o
-- marcador acusaria o vazamento). Aqui ela só deixa de ser alvo.
select pg_temp.sou(null);   -- a verificação roda sem sessão (como no aplicador)
revoke execute on function public.zz_lista_clientes() from public, authenticated, anon;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert (v ->> 'ok')::boolean and not v ? 'erro', 'e) agencias_verificar: ' || v::text;
  assert v -> 'dono' ? 'trocadas' and v -> 'dono' ? 'excecoes' and v -> 'dono' ? 'negados'
     and v -> 'dono' ? 'marcador_chamadas' and v -> 'dono' ? 'marcador_puladas', 'e) saída dono: ' || (v -> 'dono')::text;
  assert (v -> 'dono' ->> 'trocadas')::int >= 6 and (v -> 'dono' ->> 'excecoes')::int > 0 and (v -> 'dono' ->> 'negados')::int = (select count(*) from public.agencias_dono_negados() g  -- (as da zzz410 e o esquema auth)
                                               where g.nome in ('agencias_camada_expr', 'agencias_camada_aplicar') or g.esquema = 'auth'),
    'e) contagens: ' || (v -> 'dono')::text;
  assert (v -> 'dono' ->> 'marcador_chamadas')::int >= 1, 'e) chamou as funções do marcador: ' || (v -> 'dono')::text;
  assert v -> 'dono' -> 'marcador_puladas_nomes' ? 'zz_lista_clientes()', 'e) puladas com o nome: ' || (v -> 'dono')::text;
  -- as 10 funções do marcador mais lentas: só nome(args) e ms, em ordem decrescente
  assert jsonb_typeof(v -> 'dono' -> 'marcador_lentas') = 'array'
     and jsonb_array_length(v -> 'dono' -> 'marcador_lentas') between 1 and 10
     and not exists (select 1 from jsonb_array_elements(v -> 'dono' -> 'marcador_lentas') e
                      where (select array_agg(k order by k) from jsonb_object_keys(e) k) <> array['funcao', 'ms']
                         or jsonb_typeof(e -> 'ms') <> 'number'
                         or not exists (select 1 from agencias_funcoes_marcador m where m.funcao::text = e ->> 'funcao')),
    'e) marcador_lentas: ' || (v -> 'dono' -> 'marcador_lentas')::text;
  assert (select bool_and(a.ms >= b.ms) from
            (select (e ->> 'ms')::numeric ms, o from jsonb_array_elements(v -> 'dono' -> 'marcador_lentas') with ordinality x(e, o)) a
            join (select (e ->> 'ms')::numeric ms, o from jsonb_array_elements(v -> 'dono' -> 'marcador_lentas') with ordinality x(e, o)) b
              on b.o = a.o + 1) is not false, 'e) marcador_lentas em ordem';
  -- triagem: do agencias_dono com execute ou cron./net./vault. (só nomes)
  assert pg_temp.dono('public.zz_dinamica()') = 'agencias_dono' and pg_temp.dono('public.zz_cita_net()') = 'agencias_dono',
    'e) as da triagem são do agencias_dono';
  assert v -> 'dono' -> 'dinamicas' ? 'zz_dinamica()' and v -> 'dono' -> 'dinamicas' ? 'zz_cita_net()'
     and not v -> 'dono' -> 'dinamicas' ? 'zz_cron_conta()', 'e) dinamicas: ' || (v -> 'dono' -> 'dinamicas')::text;
  perform public.agencias_exigir_isolamento();
end $$;

-- ===== f) security definer nova do postgres, sem exceção: erro =====
create function public.zz_esquecida() returns int language sql stable security definer set search_path = public as $$ select 1 $$;
revoke all on function public.zz_esquecida() from public, anon, authenticated;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert v ? 'erro' and (v -> 'erro')::text like '%zz_esquecida()%', 'f) acusa a security definer esquecida: ' || v::text;
end $$;
-- com o dono certo (a regra nova do AGENCIAS.md), passa
alter function public.zz_esquecida() owner to agencias_dono;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert (v ->> 'ok')::boolean, 'f) do agencias_dono: ok: ' || v::text;
end $$;
-- função do fecho das políticas que virou do agencias_dono: erro (recursão/resposta errada no RLS)
alter function public.agencia_livre() owner to agencias_dono;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert v ? 'erro' and (v -> 'erro')::text like '%agencia_livre()%', 'f) acusa o fecho do agencias_dono: ' || v::text;
end $$;
-- rodar a zzz409 de novo a devolve ao postgres (é exceção), com o execute do agencias_dono (a ida e volta leva o grant)
\i supabase/sql/zzz409_agencias_dono.sql
select pg_temp.sem_guarda_de_novo() >= 0 as tirou_guarda_de_novo;
do $$ begin
  assert pg_temp.dono('public.agencia_livre()') = 'postgres', 'f) a zzz409 devolve a exceção ao postgres';
  assert has_function_privilege('agencias_dono', 'public.agencia_livre()', 'execute'), 'f) e o agencias_dono segue executando';
  assert pg_temp.dono('public.zz_esquecida()') = 'agencias_dono', 'f) e não mexe no que já é do agencias_dono';
end $$;
-- tabela nova com RLS sem agencias_dono_tudo: erro (as funções do dono deixariam de enxergá-la)
drop policy agencias_dono_tudo on public.zz_auditoria;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert v ? 'erro' and (v -> 'erro')::text like '%zz_auditoria (sem agencias_dono_tudo)%', 'f) acusa a tabela sem a permissiva: ' || v::text;
end $$;
create policy agencias_dono_tudo on public.zz_auditoria for all to agencias_dono using (true) with check (true);

-- ===== g) a fase do marcador acusa função que devolve dado de parceira ao admin da B7 =====
-- (do postgres e nas exceções: ignora o RLS e lê clientes inteira — o marcador de cli_p aparece)
create function public.zz_vaza() returns text language sql stable security definer set search_path = public
as $$select public.exige_nao_parceira(); /* agencias */
select string_agg(nome::text, ',') from public.clientes$$;
grant execute on function public.zz_vaza() to authenticated;
insert into agencias_funcoes_dono_postgres (funcao, motivo) values ('public.zz_vaza()', 'teste');
insert into agencias_funcoes_marcador (funcao, chamada) values ('public.zz_vaza()', 'public.zz_vaza()');
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert v ? 'erro' and (v -> 'erro')::text like '%zz_vaza()%', 'g) o marcador acusa zz_vaza: ' || v::text;
end $$;
-- a mesma leitura, mas do agencias_dono: o marcador não aparece
alter function public.zz_vaza() owner to agencias_dono;
delete from agencias_funcoes_dono_postgres where funcao = 'public.zz_vaza()'::regprocedure;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert (v ->> 'ok')::boolean, 'g) do agencias_dono, o marcador não vaza: ' || v::text;
end $$;
-- "clientes_b7 invertido": função do postgres (exceção) que devolve os ids que NÃO são da B7 — o uuid de cli_p aparece
create function public.zz_vaza_por_baixo() returns text language sql stable security definer set search_path = public
as $$select public.exige_nao_parceira(); /* agencias */
select string_agg(id::text, ',') from public.clientes c where not exists (select 1 from public.clientes_b7() b where b = c.id)$$;
grant execute on function public.zz_vaza_por_baixo() to authenticated;
insert into agencias_funcoes_dono_postgres (funcao, motivo) values ('public.zz_vaza_por_baixo()', 'teste');
insert into agencias_funcoes_marcador (funcao, chamada) values ('public.zz_vaza_por_baixo()', 'public.zz_vaza_por_baixo()');
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert v ? 'erro' and (v -> 'erro')::text like '%zz_vaza_por_baixo()%', 'g) clientes_b7 invertido: o uuid de cli_p aparece: ' || v::text;
end $$;

-- agregado que vaza: do postgres (exceção), não devolve o marcador, mas a contagem muda com as linhas da parceira
delete from agencias_funcoes_dono_postgres where funcao = 'public.zz_vaza_por_baixo()'::regprocedure;
alter function public.zz_vaza_por_baixo() owner to agencias_dono;
create function public.zz_conta_tudo() returns bigint language sql stable security definer set search_path = public
as $$select public.exige_nao_parceira(); /* agencias */
select count(*) from public.produtos$$;
grant execute on function public.zz_conta_tudo() to authenticated;
insert into agencias_funcoes_dono_postgres (funcao, motivo) values ('public.zz_conta_tudo()', 'teste');
insert into agencias_funcoes_marcador (funcao, chamada) values ('public.zz_conta_tudo()', 'public.zz_conta_tudo()');
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert v ? 'erro' and (v -> 'erro')::text like '%zz_conta_tudo() (resultado do admin B7 muda com linhas da parceira; dono: postgres, motivo: teste)%',
    'g) agregado que muda com a parceira: ' || v::text;
end $$;
-- só a ORDEM das linhas muda (aqui da 3ª chamada em diante, como um plano em cache que troca no meio da verificação):
-- não é vazamento — a comparação é do conjunto de linhas. A contagem acima continua acusada.
create sequence public.zz_ordem_seq;
create function public.zz_ordem_muda() returns setof text language plpgsql volatile security definer set search_path = public
as $$declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  if nextval('public.zz_ordem_seq') >= 3 then return query select unnest(array['b', 'a']);
  else return query select unnest(array['a', 'b']); end if;
end$$;
grant execute on function public.zz_ordem_muda() to authenticated;
alter function public.zz_ordem_muda() owner to agencias_dono;
grant usage on sequence public.zz_ordem_seq to agencias_dono;
insert into agencias_funcoes_marcador (funcao, chamada) values ('public.zz_ordem_muda()', 'public.zz_ordem_muda()');
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert nextval('public.zz_ordem_seq') > 3, 'g) a verificação chamou zz_ordem_muda em todas as passadas';
  assert v ? 'erro' and (v -> 'erro')::text like '%zz_conta_tudo() (resultado do admin B7 muda com linhas da parceira%'
     and (v -> 'erro')::text not like '%zz_ordem_muda()%',
    'g) só a ordem muda: não acusa; a contagem que muda continua acusada: ' || v::text;
end $$;
delete from agencias_funcoes_marcador where funcao = 'public.zz_ordem_muda()'::regprocedure;
drop function public.zz_ordem_muda();
drop sequence public.zz_ordem_seq;
-- um valor só (jsonb com empate sem ORDER BY, como ia_uso_resumo) que muda da 3ª chamada em diante, sem relação com as
-- linhas da parceira (plano em cache que troca entre a 2ª e a 3ª passada): a 4ª passada, já sem as linhas, dá o mesmo
-- que a 3ª, e não é acusado. A contagem que muda com a parceira (zz_conta_tudo) continua acusada.
create sequence public.zz_empate_seq;
create function public.zz_empate_muda() returns jsonb language plpgsql volatile security definer set search_path = public
as $$declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */
begin
  if nextval('public.zz_empate_seq') >= 3 then return '{"por_pessoa": ["b", "a"]}';
  else return '{"por_pessoa": ["a", "b"]}'; end if;
end$$;
grant execute on function public.zz_empate_muda() to authenticated;
alter function public.zz_empate_muda() owner to agencias_dono;
grant usage on sequence public.zz_empate_seq to agencias_dono;
insert into agencias_funcoes_marcador (funcao, chamada) values ('public.zz_empate_muda()', 'public.zz_empate_muda()');
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert nextval('public.zz_empate_seq') > 3, 'g) a verificação chamou zz_empate_muda em todas as passadas';
  assert v ? 'erro' and (v -> 'erro')::text like '%zz_conta_tudo() (resultado do admin B7 muda com linhas da parceira%'
     and (v -> 'erro')::text not like '%zz_empate_muda()%',
    'g) muda da 3ª chamada em diante sem a parceira: não acusa; a contagem continua acusada: ' || v::text;
end $$;
delete from agencias_funcoes_marcador where funcao = 'public.zz_empate_muda()'::regprocedure;
drop function public.zz_empate_muda();
drop sequence public.zz_empate_seq;
-- a mesma contagem do agencias_dono: estável
alter function public.zz_conta_tudo() owner to agencias_dono;
delete from agencias_funcoes_dono_postgres where funcao = 'public.zz_conta_tudo()'::regprocedure;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert (v ->> 'ok')::boolean, 'g) contagem do agencias_dono não muda: ' || v::text;
end $$;
-- view de dono que deixa passar o nome-marcador para o agencias_dono sem sessão: a passada sem sessão acusa
create view public.zz_v_nomes as select nome from public.clientes where '/* agencias */'::text is not null;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert v ? 'erro' and (v -> 'erro')::text like '%public.zz_v_nomes (agencias_dono sem sessão vê%', 'g) view que vaza o marcador: ' || v::text;
end $$;
drop view public.zz_v_nomes;
-- view de dono com cliente sem a camada do agencias_dono: erro de estrutura
create view public.zz_v_cli as select client_id from public.produtos where '/* agencias */'::text is not null;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert v ? 'erro' and (v -> 'erro')::text like '%zz_v_cli (view de dono com cliente sem a camada do agencias_dono)%',
    'g) view de dono sem a camada do dono: ' || v::text;
end $$;
drop view public.zz_v_cli;
-- perfis com a expressão antiga (zzz397): a passada sem sessão do agencias_dono acusa os perfis da parceira
drop policy agencia_camada on public.perfis;
create policy agencia_camada on public.perfis as restrictive for all to public
  using (agencia_id = (select public.minha_agencia()) or (select public.minha_agencia()) is null)
  with check (agencia_id = (select public.minha_agencia()) or (select public.minha_agencia()) is null);
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert v ? 'erro' and (v -> 'erro')::text like '%public.perfis (agencias_dono sem sessão vê%', 'perfis antigo: ' || v::text;
end $$;
-- nenhuma função chamada no marcador: erro
delete from agencias_funcoes_marcador;
do $$
declare v jsonb := public.agencias_verificar();
begin
  assert v ? 'erro' and (v -> 'erro')::text like '%marcador: nenhuma função chamada%', 'g) marcador vazio: ' || v::text;
end $$;

rollback;
