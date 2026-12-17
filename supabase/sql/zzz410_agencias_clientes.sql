-- AGÊNCIAS PARCEIRAS — ETAPA 3: DONO DO CLIENTE, NOME POR AGÊNCIA E CAMADA POR MÓDULO
-- Sem begin/commit próprios: o aplicador (.github/publicar/aplicar-sql.sh) envolve o arquivo numa transação e confere
-- public.agencias_exigir_isolamento() antes do commit. Pode rodar mais de uma vez. Roda depois da zzz409.
--
--   0) agencias_verificar(): as declarações e o diagnóstico que o #302 pôs na zzz401 (já registrada no banco real) entram
--      na definição que está no ar, se faltarem (veja a seção 0).
--   1) public.agencias_tabelas_modulo(tabela, modulo): mapa "tabela com cliente → módulo da agência". Só do dono (RLS,
--      sem grants). Tabela com cliente fora do mapa fica FECHADA para a parceira (aberta para a B7, como hoje).
--   2) public.agencia_libera_tabela(p_tabela): não sou parceira, ou sou portal/sem sessão (agencia_livre: o portal e
--      anon continuam livres na camada), ou a tabela está no mapa num módulo que a minha agência tem. Fecho das
--      políticas: do postgres (exceção).
--   3) public.agencias_camada_expr(tabela) e public.agencias_camada_aplicar(tabela): o construtor ÚNICO da expressão
--      da agencia_camada (o mesmo texto da seção 7 da zzz409 — clientes, perfis, tabela com cliente — mais o termo
--      "and (select public.agencia_libera_tabela('<tabela>'))" em clientes e nas tabelas com cliente) e quem a grava.
--      Migração nova com tabela de cliente usa agencias_camada_aplicar (veja AGENCIAS.md, regra 1).
--      notificacoes: a parceira vê também as dela sem cliente (client_id nulo e destinatario_id = auth.uid()).
--   4) agencia_camada refeita (o laço da zzz397/zzz409) em clientes e nas tabelas com cliente.
--   5) clientes_nome_unico passa a ser (agencia_id, lower(btrim(nome))): cria o novo, derruba o velho, dá o nome velho
--      ao novo (a tela traduz o 23505 por ele).
--   6) dono do cliente: clientes.agencia_id sem padrão e o gatilho clientes_agencia_dono (BEFORE INSERT, security
--      definer, do agencias_dono): com sessão, agencia_id = minha_agencia() (outra explícita = 42501); sem sessão, sem
--      perfil ou papel que passa por cima do RLS (postgres, service_role: agencia_de_quem_grava() nula), mantém o
--      recebido, padrão B7.
--   7) _clientes_separar_interno (BEFORE INSERT/UPDATE, grava clientes_interno do new.id): com o agencias_dono o
--      cadastro de cliente pela parceira dava 42501 (o id novo ainda não é cliente dela). Volta para o postgres
--      (exceção "gatilho que grava só a linha do próprio cliente") com uma guarda na definição que está no ar: com
--      sessão (agencia_de_quem_grava()), um new.id que já é cliente de OUTRA agência é 42501 (senão "insert ... on conflict do nothing" com o
--      id de um cliente da B7 reescreveria o clientes_interno dela antes do conflito).
--   8) zz_auditar_cliente (_auditar_cliente_excluido, grava em auditoria, tabela da B7 sem cliente): WHEN
--      (old.agencia_id = B7), como o clientes_site_avatar da zzz409. Sem ele, a parceira não exclui o próprio cliente
--      (42501 dentro do agencias_dono) e, se fosse do postgres, a auditoria da B7 mostraria o nome do cliente dela.
--   9) storage.objects: a restritiva (zzz400/zzz409, to authenticated, agencias_dono) aceita também, para a parceira
--      com o módulo clientes, objetos de client-logos cuja primeira pasta é um cliente dela. novos/ continua fechado.
--  11b) _posso_gerir_cliente(uuid), meu_papel_cliente(uuid) e exigir_nivel(text, integer): a guarda da zzz399 sai e
--      elas entram em agencias_funcoes_sem_guarda (era a seção 2c da zzz411; aqui para a verificação desta migração
--      passar sozinha: a parceira excluindo o próprio cliente passa pelo gatilho zz_trava_nivel -> exigir_nivel).
--  11c) EXECUTE de cliente_da_minha_agencia(uuid), agencia_livre() e minha_agencia() para o agencias_dono (era da
--      seção 1 da zzz411; a verificação desta migração já depende dele).

set local lock_timeout = '5s';

-- ===== 0) agencias_verificar() no banco real: as declarações e o diagnóstico que o #302 pôs na zzz401 =====
-- A zzz401 já estava aplicada e registrada no banco real quando o #302 a mudou (declarações erro_passo/erro_msg/erro_tab/
-- erro_esq, os erro_passo := ... e a mensagem do usuário de verificação com fase/passo/tabela). O aplicador nunca roda
-- de novo arquivo registrado: lá agencias_verificar() é a da zzz401 VELHA mais as trocas da zzz402 e da zzz409, e a
-- seção 12 abaixo e a zzz412 usam erro_msg/erro_tab/erro_esq/erro_passo ("erro_msg" is not a known variable). Aqui as
-- mesmas seis mudanças da zzz401 nova entram NA DEFINIÇÃO QUE ESTÁ NO AR (substituição conferida: cada ponto exatamente
-- 1 vez, senão a migração inteira volta). Já com erro_passo declarado (a zzz401 nova, ou esta seção já rodou): nada a
-- fazer. O resultado é a mesma função da cadeia com a zzz401 nova (testes/sql/agencias.sh compara).
do $$
declare
  d text; n text; i int;
  trocas constant text[][] := array[
    [$v$
begin
  -- ===== 1) estrutura =====
$v$,
     $v$
  erro_passo text; erro_msg text; erro_tab text; erro_esq text;   -- diagnóstico curto (sem contexto nem corpo de função)
begin
  -- ===== 1) estrutura =====
$v$],
    [$v$        if fase = 1 then
          insert into public.agencias (id, nome, modulos)$v$,
     $v$        erro_passo := 'agencias';
        if fase = 1 then
          insert into public.agencias (id, nome, modulos)$v$],
    [$v$          execute format('insert into auth.users (%1$s)$v$,
     $v$          erro_passo := 'auth.users';
          execute format('insert into auth.users (%1$s)$v$],
    [$v$        -- admin coerente com as CHECKs do banco real$v$,
     $v$        erro_passo := 'perfis';
        -- admin coerente com as CHECKs do banco real$v$],
    [$v$        if fase = 1 then
          insert into public.clientes (id, nome, agencia_id) values (cli_p,$v$,
     $v$        erro_passo := 'clientes';
        if fase = 1 then
          insert into public.clientes (id, nome, agencia_id) values (cli_p,$v$],
    [$v$        get stacked diagnostics restricao = constraint_name;
        erros := erros || format('não consegui criar usuário de verificação (SQLSTATE %s%s)', sqlstate,
                                 case when coalesce(restricao, '') <> '' then ', restrição ' || restricao else '' end);
$v$,
     $v$        get stacked diagnostics restricao = constraint_name, erro_msg = message_text, erro_tab = table_name, erro_esq = schema_name;
        erros := erros || format('não consegui criar usuário de verificação (SQLSTATE %s%s) [fase %s, passo %s%s: %s]', sqlstate,
                                 case when coalesce(restricao, '') <> '' then ', restrição ' || restricao else '' end,
                                 fase, erro_passo,
                                 case when coalesce(erro_tab, '') <> '' then ', tabela ' || concat_ws('.', nullif(erro_esq, ''), erro_tab) else '' end,
                                 left(split_part(erro_msg, chr(10), 1), 160));
$v$]
  ];
begin
  d := pg_get_functiondef('public.agencias_verificar()'::regprocedure);
  if position('erro_passo text;' in d) = 0 then
    n := d;
    for i in 1 .. array_length(trocas, 1) loop
      if (length(n) - length(replace(n, trocas[i][1], ''))) / length(trocas[i][1]) <> 1 then
        raise exception 'zzz410: não achei o ponto % da zzz401 nova em agencias_verificar.', i;
      end if;
      n := replace(n, trocas[i][1], trocas[i][2]);
    end loop;
    execute n;
  end if;
  d := pg_get_functiondef('public.agencias_verificar()'::regprocedure);
  if position('erro_passo text; erro_msg text; erro_tab text; erro_esq text;' in d) = 0
     or position('erro_passo := ''clientes'';' in d) = 0 or position('passo %s%s: %s]' in d) = 0 then
    raise exception 'zzz410: agencias_verificar sem as declarações da zzz401 nova.';
  end if;
end $$;
revoke all on function public.agencias_verificar() from public, anon, authenticated, service_role;

-- ===== 1) mapa tabela → módulo =====
create table if not exists public.agencias_tabelas_modulo (
  tabela text primary key,
  modulo text not null
);
alter table public.agencias_tabelas_modulo enable row level security;
revoke all on table public.agencias_tabelas_modulo from public, anon, authenticated, service_role;
drop policy if exists agencia_camada on public.agencias_tabelas_modulo;
create policy agencia_camada on public.agencias_tabelas_modulo as restrictive for all to public
  using ((select not public.sou_parceira())) with check ((select not public.sou_parceira()));
drop policy if exists agencias_dono_tudo on public.agencias_tabelas_modulo;
create policy agencias_dono_tudo on public.agencias_tabelas_modulo as permissive for all to agencias_dono using (true) with check (true);
insert into public.agencias_tabelas_modulo (tabela, modulo)
select t, 'clientes' from unnest(array['clientes', 'clientes_interno', 'cliente_marca', 'cliente_responsaveis', 'cliente_inteligencia',
  'produtos', 'provas', 'perfil_clientes', 'servico_historico', 'atividades', 'notificacoes',
  -- views que a tela de Clientes lê (hoje invoker: seguem a camada das tabelas; no mapa para valer se virarem de dono)
  'clientes_resumo']) t
on conflict (tabela) do update set modulo = excluded.modulo;

-- ===== 2) a tabela está liberada para mim? =====
create or replace function public.agencia_libera_tabela(p_tabela text)
returns boolean language sql stable security definer set search_path = public as $$
  select not public.sou_parceira() or public.agencia_livre()
      or exists (select 1 from public.agencias_tabelas_modulo m where m.tabela = p_tabela and public.agencia_tem_modulo(m.modulo))
$$;
revoke all on function public.agencia_libera_tabela(text) from public;
grant execute on function public.agencia_libera_tabela(text) to authenticated, anon;
insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
values ('public.agencia_libera_tabela(text)', 'fecho das políticas')
on conflict (funcao) do nothing;
-- ajudante de agência sem a guarda (a guarda daria 42501 à parceira dentro das políticas). Na lista para continuar
-- aceita mesmo quando nenhuma política a cita (ex.: a zzz409 rodada de novo à mão antes da zzz410)
insert into public.agencias_funcoes_sem_guarda (assinatura, motivo)
values ('public.agencia_libera_tabela(text)', 'ajudante de agência chamado pela agencia_camada; devolve só um booleano')
on conflict (assinatura) do nothing;
do $$ begin
  if pg_get_userbyid((select proowner from pg_proc where oid = 'public.agencia_libera_tabela(text)'::regprocedure)) <> 'postgres' then
    alter function public.agencia_libera_tabela(text) owner to postgres;
    grant execute on function public.agencia_libera_tabela(text) to agencias_dono;
  end if;
end $$;

-- ===== 3) construtor da expressão da agencia_camada =====
-- clientes, perfis e tabela com cliente: o texto da seção 7 da zzz409, byte a byte; em clientes e nas tabelas com
-- cliente, mais "and (select public.agencia_libera_tabela('<tabela>'))". Demais: "não sou parceira".
create or replace function public.agencias_camada_expr(p_tabela regclass)
returns text language plpgsql stable set search_path = public, pg_catalog as $$
declare nome text; col text; expr text;
begin
  select c.relname into nome from pg_class c
   where c.oid = p_tabela and c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p');
  if nome is null then
    raise exception 'agencias_camada_expr: % não é tabela de public.', p_tabela;
  end if;
  select a.attname into col from pg_attribute a
   where a.attrelid = p_tabela and a.attnum > 0 and not a.attisdropped
     and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
   order by a.attname = 'client_id' desc limit 1;

  if nome = 'clientes' then
    expr := '((select public.agencia_livre()) and current_user <> ''agencias_dono'')'
            ' or agencia_id = (select public.minha_agencia())'
            ' or (current_user = ''agencias_dono'' and (select auth.uid()) is null and agencia_id = ''00000000-0000-0000-0000-0000000000b7''::uuid)';
  elsif nome = 'perfis' then
    return 'agencia_id = (select public.minha_agencia())'
           ' or ((select public.minha_agencia()) is null'
           ' and (current_user <> ''agencias_dono'' or agencia_id = ''00000000-0000-0000-0000-0000000000b7''::uuid))';
  elsif col is not null then
    expr := format('((select public.agencia_livre()) and current_user <> ''agencias_dono'')'
                   ' or %1$I in (select public.clientes_da_minha_agencia())'
                   ' or (current_user = ''agencias_dono'' and (select auth.uid()) is null and %1$I in (select public.clientes_b7()))'
                   ' or (current_user = ''agencias_dono'' and (select auth.uid()) is not null and (select public.agencia_livre())'
                   ' and %1$I in (select public.clientes_da_agencia_da_sessao()))'
                   ' or ((select not public.sou_parceira()) and (%1$I is null or public.cliente_orfao(%1$I)))', col);
    -- notificacoes: as do próprio destinatário sem cliente (avisos pessoais) também para a parceira
    if nome = 'notificacoes' and exists (select 1 from pg_attribute a where a.attrelid = p_tabela and a.attnum > 0
                                          and not a.attisdropped and a.attname = 'destinatario_id') then
      expr := expr || format(' or (%I is null and destinatario_id = (select auth.uid()))', col);
    end if;
  else
    return '(select not public.sou_parceira())';
  end if;
  return format('(%s) and (select public.agencia_libera_tabela(%L))', expr, nome);
end $$;

-- grava a agencia_camada (e a agencias_dono_tudo) de uma tabela de public com RLS, com a expressão acima
create or replace function public.agencias_camada_aplicar(p_tabela regclass)
returns void language plpgsql set search_path = public, pg_catalog as $$
declare e text := public.agencias_camada_expr(p_tabela); nome text; rls boolean;
begin
  select c.relname, c.relrowsecurity into nome, rls from pg_class c where c.oid = p_tabela;
  if nome in ('agencias', 'b7_migracoes', 'agencias_funcoes_sem_guarda', 'agencias_funcoes_dono_postgres',
              'agencias_funcoes_marcador', 'agencias_tabelas_modulo', 'sistema_config') then
    raise exception 'agencias_camada_aplicar: % tem camada própria (ou nenhuma).', nome;
  end if;
  if not rls then
    raise exception 'agencias_camada_aplicar: % sem RLS — crie as políticas normais e ligue o RLS antes.', nome;
  end if;
  execute format('drop policy if exists agencia_camada on %s', p_tabela);
  execute format('create policy agencia_camada on %s as restrictive for all to public using (%s) with check (%s)', p_tabela, e, e);
  if not exists (select 1 from pg_policy p where p.polrelid = p_tabela and p.polname = 'agencias_dono_tudo') then
    execute format('create policy agencias_dono_tudo on %s as permissive for all to agencias_dono using (true) with check (true)', p_tabela);
  end if;
end $$;
revoke all on function public.agencias_camada_expr(regclass), public.agencias_camada_aplicar(regclass)
  from public, anon, authenticated, service_role;

-- ===== 4) agencia_camada refeita em clientes e nas tabelas com cliente =====
do $$
declare r record;
begin
  for r in
    select c.oid from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
       and c.relname not in ('agencias', 'b7_migracoes', 'agencias_funcoes_sem_guarda', 'agencias_funcoes_dono_postgres',
                             'agencias_funcoes_marcador', 'agencias_tabelas_modulo')
       and (c.relname = 'clientes' or exists (
             select 1 from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
                and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype))
     order by c.relname
  loop
    perform public.agencias_camada_aplicar(r.oid);
  end loop;
end $$;

-- ===== 5) nome único por agência =====
do $$
declare d text;
begin
  select indexdef into d from pg_indexes where schemaname = 'public' and indexname = 'clientes_nome_unico';
  if d is not null and position('agencia_id' in d) > 0 then return; end if;
  drop index if exists public.clientes_nome_unico_agencia;
  create unique index clientes_nome_unico_agencia on public.clientes (agencia_id, lower(btrim(nome)));
  drop index if exists public.clientes_nome_unico;
  alter index public.clientes_nome_unico_agencia rename to clientes_nome_unico;
end $$;

-- ===== 6) dono do cliente =====
alter table public.clientes alter column agencia_id drop default;
-- a agência de quem grava, para os gatilhos de clientes: nula sem sessão, sem perfil, ou quando o papel da requisição
-- passa por cima do RLS (postgres, service_role — mesmo com um uid sobrando na sessão). Dentro de uma security definer o
-- current_user é o dono, mas o "role" da requisição não muda. Invoker; só os gatilhos (donos) executam.
create or replace function public.agencia_de_quem_grava()
returns uuid language sql stable set search_path = public as $$
  select case when public.agencias_uid() is not null and not exists (
                     select 1 from pg_roles r
                      where r.rolname = coalesce(nullif(current_setting('role', true), 'none'), session_user::text)
                        and (r.rolsuper or r.rolbypassrls))
              then public.minha_agencia() end
$$;
revoke all on function public.agencia_de_quem_grava() from public, anon, authenticated, service_role;
grant execute on function public.agencia_de_quem_grava() to agencias_dono;
create or replace function public.clientes_agencia_dono()
returns trigger language plpgsql security definer set search_path = public as $$
declare v uuid := public.agencia_de_quem_grava();
begin
  if v is null then   -- sem sessão (postgres, service_role) ou sem perfil: o recebido, padrão B7 (a camada decide o resto)
    new.agencia_id := coalesce(new.agencia_id, '00000000-0000-0000-0000-0000000000b7'::uuid);
    return new;
  end if;
  if new.agencia_id is not null and new.agencia_id <> v then
    raise exception 'Recurso não liberado para a sua agência.' using errcode = '42501';
  end if;
  new.agencia_id := v;
  return new;
end $$;
revoke all on function public.clientes_agencia_dono() from public, anon, authenticated, service_role;
do $$ begin
  if pg_get_userbyid((select proowner from pg_proc where oid = 'public.clientes_agencia_dono()'::regprocedure)) <> 'agencias_dono' then
    alter function public.clientes_agencia_dono() owner to agencias_dono;
  end if;
end $$;
create or replace trigger clientes_agencia_dono before insert on public.clientes
  for each row execute function public.clientes_agencia_dono();

-- ===== 7) _clientes_separar_interno: do postgres, com guarda (na definição que está no ar) =====
do $$
declare
  f regprocedure := to_regprocedure('public._clientes_separar_interno()');
  d text; n text;
  guarda constant text := '  if public.agencia_de_quem_grava() is not null and exists (select 1 from public.clientes c where c.id = new.id'
    || ' and c.agencia_id <> public.agencia_de_quem_grava()) then  /* zzz410: só a linha do próprio cliente */' || chr(10)
    || '    raise exception ''Recurso não liberado para a sua agência.'' using errcode = ''42501'';' || chr(10)
    || '  end if;' || chr(10);
begin
  if f is null then
    raise notice 'zzz410: _clientes_separar_interno não existe — nada a fazer';
    return;
  end if;
  d := pg_get_functiondef(f);
  if position('zzz410' in d) = 0 then
    n := regexp_replace(d, '(\n[[:space:]]*begin[[:space:]]*\n)', '\1' || guarda, 'i');
    if n = d or position('zzz410' in n) = 0 then
      raise exception 'zzz410: não achei o begin de _clientes_separar_interno.';
    end if;
    execute n;
  end if;
  insert into public.agencias_funcoes_dono_postgres (funcao, motivo)
  values (f, 'gatilho que grava só a linha do próprio cliente')
  on conflict (funcao) do update set motivo = excluded.motivo;
  if pg_get_userbyid((select proowner from pg_proc where oid = f)) <> 'postgres' then
    execute format('alter routine %s owner to postgres', f);
    execute format('grant execute on routine %s to agencias_dono', f);
  end if;
  execute format('revoke all on function %s from public, anon, authenticated', f);
  if (select count(*) from regexp_matches(pg_get_functiondef(f), 'zzz410', 'g')) <> 1 then
    raise exception 'zzz410: _clientes_separar_interno sem a guarda (ou com mais de uma).';
  end if;
end $$;

-- ===== 8) gatilhos de exclusão que são da B7: só cliente da B7 =====
-- zz_auditar_cliente: a auditoria é da B7. zz_trava_exclusao_cliente (_clientes_trava_exclusao -> limite_admin, a trava
-- que o super admin põe nos admins DA B7): para a parceira ela batia na guarda de limite_admin (42501 "Recurso não
-- liberado") e a parceira não excluía o próprio cliente. Com o WHEN, cliente da B7 segue exatamente como antes; o da
-- parceira não passa por essa trava (a tela da parceira já não consulta limite_admin) — e ela só alcança os clientes
-- dela (agencia_camada). Gatilho que não existe: notice.
do $$
declare d text; n text; g text;
begin
  foreach g in array array['zz_auditar_cliente', 'zz_trava_exclusao_cliente'] loop
    select pg_get_triggerdef(t.oid) into d from pg_trigger t
     where t.tgrelid = 'public.clientes'::regclass and t.tgname = g and not t.tgisinternal;
    if d is null then
      raise notice 'zzz410: gatilho % não existe — nada a fazer', g;
      continue;
    end if;
    continue when position('agencia_id' in d) > 0;   -- já tem o WHEN
    if position(' INSERT' in d) > 0 then
      raise exception 'zzz410: % dispara em INSERT (sem OLD) — revisar antes.', g;
    end if;
    if position(' FOR EACH ROW WHEN (' in d) > 0 then
      n := regexp_replace(d, ' FOR EACH ROW WHEN \((.*)\) EXECUTE ',
                          ' FOR EACH ROW WHEN ((\1) AND (old.agencia_id = ''00000000-0000-0000-0000-0000000000b7''::uuid)) EXECUTE ');
    else
      n := replace(d, ' FOR EACH ROW EXECUTE ', ' FOR EACH ROW WHEN (old.agencia_id = ''00000000-0000-0000-0000-0000000000b7''::uuid) EXECUTE ');
    end if;
    if n = d or left(n, 15) <> 'CREATE TRIGGER ' then raise exception 'zzz410: definição inesperada do gatilho %.', g; end if;
    execute 'CREATE OR REPLACE TRIGGER ' || substr(n, 16);
    if position('agencia_id' in (select pg_get_triggerdef(t.oid) from pg_trigger t
                                  where t.tgrelid = 'public.clientes'::regclass and t.tgname = g)) = 0 then
      raise exception 'zzz410: o gatilho % não recebeu o WHEN.', g;
    end if;
  end loop;
end $$;

-- ===== 9) storage: logos dos clientes da parceira =====
do $$ begin
  if to_regclass('storage.objects') is not null then
    drop policy if exists agencia_camada on storage.objects;
    create policy agencia_camada on storage.objects
      as restrictive for all to authenticated, agencias_dono
      using ((select not public.sou_parceira())
             or (bucket_id = 'client-logos' and (select public.agencia_libera_tabela('clientes'))
                 and split_part(name, '/', 1) in (select c::text from public.clientes_da_minha_agencia() c)))
      with check ((select not public.sou_parceira())
             or (bucket_id = 'client-logos' and (select public.agencia_libera_tabela('clientes'))
                 and split_part(name, '/', 1) in (select c::text from public.clientes_da_minha_agencia() c)));
  end if;
end $$;

-- ===== 10) views de dono com cliente: o mesmo termo do módulo =====
-- As views de dono (sem security_invoker) embrulhadas pela zzz398/zzz409 só cortam por agência: a parceira lia por elas
-- tabelas que o módulo dela fecha (conteudos_portal, status_itens_portal). Por fora entra mais uma camada, marcador
-- '/* agencias modulo */', com "(select public.agencia_libera_tabela('<view>'))": view fora do mapa = fechada para a
-- parceira; portal e sem sessão continuam livres (agencia_livre()); B7 igual. create or replace view perde as camadas:
-- rode o bloco da zzz398, a 7b da zzz409 e este de novo.
do $$
declare r record; def text; col text; opcoes text;
begin
  for r in
    select c.oid, c.relname, c.reloptions from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
       and not coalesce((select o.option_value::boolean from pg_options_to_table(c.reloptions) o
                          where o.option_name = 'security_invoker'), false)
     order by c.relname
  loop
    def := pg_get_viewdef(r.oid);
    continue when position('/* agencias */' in def) = 0 or position('/* agencias modulo */' in def) > 0;
    col := null;
    select a.attname into col from pg_attribute a
     where a.attrelid = r.oid and a.attnum > 0 and not a.attisdropped
       and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
     order by a.attname = 'client_id' desc limit 1;
    continue when col is null and r.relname not in ('clientes_resumo', 'status_itens_portal');
    def := regexp_replace(def, ';\s*$', '');
    opcoes := case when r.reloptions is null then '' else format(' with (%s)', array_to_string(r.reloptions, ', ')) end;
    execute format('create or replace view public.%I%s as select * from (%s) agencias_m'
                   ' where ''/* agencias modulo */''::text is not null and (select public.agencia_libera_tabela(%L))',
                   r.relname, opcoes, def, r.relname);
    raise notice 'zzz410: view % com o termo do módulo', r.relname;
  end loop;
end $$;

-- ===== 11) o que é só do dono não fica com o agencias_dono =====
-- (a zzz409 dá ao agencias_dono, por default privileges, tudo o que o postgres cria em public.) O mapa fica com a
-- agencias_dono_tudo só porque a verificação a exige em toda tabela com RLS fora das de controle; sem grant, ela não
-- abre nada. agencias_dono_negados() e a passada sem sessão da verificação tratam o mapa como tabela de controle.
revoke all on table public.agencias_tabelas_modulo from agencias_dono;
revoke all on function public.agencias_camada_expr(regclass), public.agencias_camada_aplicar(regclass) from agencias_dono;
do $$
declare d text; n text;
  velho constant text := $v$'agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador'))$v$;
begin
  d := pg_get_functiondef('public.agencias_dono_negados()'::regprocedure);
  if position('agencias_tabelas_modulo' in d) = 0 then
    if (length(d) - length(replace(d, velho, ''))) / length(velho) <> 1 then
      raise exception 'zzz410: não achei as tabelas de controle em agencias_dono_negados.';
    end if;
    execute replace(d, velho, $v$'agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador', 'agencias_tabelas_modulo'))$v$);
  end if;
end $$;
revoke all on function public.agencias_dono_negados() from public, anon, authenticated, service_role;

-- tira a linha de guarda da zzz399 (plpgsql) de uma função, na definição que está no ar: a linha exata 1 vez e o
-- marcador '/* agencias */' 1 vez, senão exceção. Usada quando a zzz399 é reaplicada (o ensaio reaplica tudo) depois da
-- zzz410: ela só conhece a guarda velha e a poria de volta.
create or replace function pg_temp.zzz410_tirar_guarda_velha(o oid, nome text) returns void language plpgsql as $$
declare
  velha constant text := 'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */' || chr(10);
  s text := (select prosrc from pg_proc where oid = o); d text := pg_get_functiondef(o);
begin
  if (length(s) - length(replace(s, velha, ''))) / length(velha) <> 1
     or (length(s) - length(replace(s, '/* agencias */', ''))) / length('/* agencias */') <> 1
     or (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
    raise exception 'zzz410: não consegui tirar a guarda velha de %.', nome;
  end if;
  execute replace(d, s, replace(s, velha, ''));
  if position('/* agencias */' in (select prosrc from pg_proc where oid = o)) > 0 then
    raise exception 'zzz410: a guarda velha de % não saiu.', nome;
  end if;
  raise notice 'zzz410: guarda velha (de novo) tirada de %', nome;
end $$;

-- ===== 11b) ajudantes sem a guarda velha (eram a seção 2c da zzz411) =====
-- Vieram da zzz411 para cá: o aplicador confere agencias_exigir_isolamento() no fim de CADA arquivo, e a sonda
-- "parceira exclui o próprio cliente" desta migração (seção 12) passa pelo gatilho zz_trava_nivel -> exigir_nivel;
-- com a guarda da zzz399 ali, a verificação ficava vermelha na zzz410 e o arquivo voltava inteiro.
-- _posso_gerir_cliente(uuid) (cliente_pessoas e cliente_definir_papel: "sou admin ou dono deste cliente") e
-- meu_papel_cliente(uuid) (o papel de QUEM CHAMA no cliente) são security definer que authenticated executa: a zzz399
-- lhes deu a guarda exige_nao_parceira(), e o portal/admin da parceira levava 42501 ("Recurso não liberado...") dentro
-- da RPC já liberada. exigir_nivel(text, integer): o mesmo, no gatilho zz_trava_nivel, quando a parceira grava o próprio
-- cliente; ela só confere o nível de quem chama (void) e continua valendo para a equipe da parceira. A guarda sai (contagem exata) e elas entram em agencias_funcoes_sem_guarda: só devolvem um
-- booleano/papel sobre quem chama, e as RPCs que as chamam já exigem cliente da agência (agencias:cliente).
do $$
declare
  ajud constant text[] := array['public._posso_gerir_cliente(uuid)', 'public.meu_papel_cliente(uuid)', 'public.exigir_nivel(text, integer)'];
  linha_sql constant text := 'select public.exige_nao_parceira(); /* agencias */' || chr(10);
  a text; o oid; s text; d text; lang text;
begin
  foreach a in array ajud loop
    o := to_regprocedure(a);
    if o is null then raise notice 'zzz410: % não existe — nada a fazer', a; continue; end if;
    select p.prosrc, l.lanname into s, lang from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = o;
    if (select prosecdef from pg_proc where oid = o) and position('/* agencias */' in s) > 0 then
      if lang = 'sql' then
        if left(s, length(linha_sql)) <> linha_sql
           or (length(s) - length(replace(s, '/* agencias */', ''))) / length('/* agencias */') <> 1 then
          raise exception 'zzz410: não achei a guarda de % (1ª linha do corpo sql).', a;
        end if;
        d := pg_get_functiondef(o);
        if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then
          raise exception 'zzz410: definição inesperada de %.', a;
        end if;
        execute replace(d, s, substr(s, length(linha_sql) + 1));
      elsif lang = 'plpgsql' then
        perform pg_temp.zzz410_tirar_guarda_velha(o, a);
      else
        raise exception 'zzz410: % em linguagem inesperada (%).', a, lang;
      end if;
      if position('/* agencias */' in (select prosrc from pg_proc where oid = o)) > 0 then
        raise exception 'zzz410: a guarda de % não saiu.', a;
      end if;
      raise notice 'zzz410: % sem a guarda velha', a;
    end if;
    insert into public.agencias_funcoes_sem_guarda (assinatura, motivo)
    values (a, case when a = 'public.exigir_nivel(text, integer)'
                    then 'zzz410: checa o nível de QUEM CHAMA no módulo (void; nivel_modulo por agência, zzz402); o gatilho zz_trava_nivel a chama'
                    else 'ajudante das RPCs liberadas (zzz410/zzz411): diz só o papel de quem chama no cliente' end)
    on conflict (assinatura) do update set motivo = excluded.motivo;
  end loop;
end $$;

-- ===== 11c) execute do agencias_dono nas funções da camada (era da seção 1 da zzz411) =====
-- Veio da zzz411 para cá: sem ele a verificação desta migração acusava conferir_permissoes() (resultado do
-- admin B7 mudando com linhas da parceira) e o aplicador voltaria o arquivo. A zzz411 só o repetia.
grant execute on function public.cliente_da_minha_agencia(uuid), public.agencia_livre(), public.minha_agencia() to agencias_dono;

-- ===== 12) agencias_verificar(): views com o termo do módulo e a parceira exclui o próprio cliente =====
-- Substituição conferida (como a zzz402/zzz409). A exclusão roda no bloco sempre desfeito, como o admin da P_VERIF,
-- sobre um cliente novo dela: só um booleano e, se falhar, o SQLSTATE (sem texto de erro nem corpo de função).
do $$
declare
  d text; n text; i int;
  trocas constant text[][] := array[
    [$v$passada int; saidas jsonb := '{}'; nomes_puladas text[] := '{}'; marc_f text;
$v$, $v$passada int; saidas jsonb := '{}'; nomes_puladas text[] := '{}'; marc_f text;
  /* zzz410: parceira exclui */ exclui_ok boolean; exclui_estado text; exclui_det text; erro_ctx text; cli_x uuid := gen_random_uuid();
$v$],
    [$v$  select count(*)::int into n_trocadas from pg_proc p$v$, $v$  -- zzz410: view de dono com cliente sem o termo do módulo
  select coalesce(array_agg(c.oid::regclass::text || ' (view de dono com cliente sem o termo do módulo)' order by c.relname), '{}')
    into novos
    from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
     and not coalesce((select o.option_value::boolean from pg_options_to_table(c.reloptions) o
                        where o.option_name = 'security_invoker'), false)
     and position('/* agencias */' in pg_get_viewdef(c.oid)) > 0 and position('/* agencias modulo */' in pg_get_viewdef(c.oid)) = 0
     and (c.relname in ('clientes_resumo', 'status_itens_portal') or exists (
           select 1 from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
              and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype));
  erros := erros || novos;
  select count(*)::int into n_trocadas from pg_proc p$v$],
    [$v$'agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador'))
                order by 4 loop$v$, $v$'agencias_funcoes_dono_postgres', 'agencias_funcoes_marcador',
                                                                   'agencias_tabelas_modulo'))
                order by 4 loop$v$],
    [$v$
    raise sqlstate 'P0B7F';
$v$, $v$
    /* zzz410: a parceira exclui um cliente novo dela */
    if criado then
      exclui_ok := false;
      perform set_config('request.jwt.claims', '', true);
      perform set_config('request.jwt.claim.sub', '', true);
      perform set_config('request.jwt.claim.role', '', true);
      perform set_config('teste.uid', '', true);
      insert into public.clientes (id, nome, agencia_id) values (cli_x, marcador || '-x', ag_p);
      perform set_config('request.jwt.claims', json_build_object('sub', uid_p, 'role', 'authenticated')::text, true);
      perform set_config('request.jwt.claim.sub', uid_p::text, true);
      perform set_config('request.jwt.claim.role', 'authenticated', true);
      perform set_config('teste.uid', uid_p::text, true);
      execute 'set local role authenticated';
      begin
        delete from public.clientes where id = cli_x;
        get diagnostics n = row_count;
        exclui_ok := n = 1;
      exception when others then
        exclui_estado := sqlstate;
        get stacked diagnostics erro_msg = message_text, erro_tab = table_name, erro_esq = schema_name, erro_ctx = pg_exception_context;
        exclui_det := regexp_replace(left(split_part(erro_msg, chr(10), 1), 120), '[0-9]{7,}', '#', 'g') || case when coalesce(erro_tab, '') <> '' then ' [tabela ' || concat_ws('.', nullif(erro_esq, ''), erro_tab) || ']' else '' end || coalesce(' [funções: ' || (select string_agg(zzf.x[1], ' < ' order by zzf.o) from regexp_matches(coalesce(erro_ctx, ''), 'function "?([[:alnum:]_.]+)"?', 'g') with ordinality zzf(x, o)) || ']', '');
      end;
      execute 'reset role';
      perform set_config('request.jwt.claims', '', true);
      perform set_config('request.jwt.claim.sub', '', true);
      perform set_config('request.jwt.claim.role', '', true);
      perform set_config('teste.uid', '', true);
      if not exclui_ok then
        erros := erros || format('parceira_exclui_cliente (%s)', coalesce('SQLSTATE ' || exclui_estado || ': ' || exclui_det, 'nenhuma linha'));
      end if;
    else
      -- sem o cliente/admin da P_VERIF a prova não rodou: é erro, nunca um nulo que passa
      exclui_ok := false;
      erros := erros || 'parceira_exclui_cliente (não rodou: P_VERIF não criada)'::text;
    end if;

    raise sqlstate 'P0B7F';
$v$],
    [$v$'marcador_puladas_nomes', to_jsonb(nomes_puladas)));$v$,
     $v$'marcador_puladas_nomes', to_jsonb(nomes_puladas)))
    || jsonb_build_object('parceira_exclui_cliente', exclui_ok, 'parceira_exclui_cliente_sqlstate', exclui_estado,
         'parceira_exclui_cliente_detalhe', exclui_det);  /* zzz410 */$v$]
  ];
begin
  d := pg_get_functiondef('public.agencias_verificar()'::regprocedure);
  if position('zzz409: dono' in d) = 0 then
    raise exception 'zzz410: agencias_verificar sem as partes da zzz409 (rode a zzz409 antes).';
  end if;
  if position('zzz410: parceira exclui' in d) = 0 then
    n := d;
    for i in 1 .. array_length(trocas, 1) loop
      if (length(n) - length(replace(n, trocas[i][1], ''))) / length(trocas[i][1]) <> 1 then
        raise exception 'zzz410: não achei o ponto % de agencias_verificar.', i;
      end if;
      n := replace(n, trocas[i][1], trocas[i][2]);
    end loop;
    execute n;
  end if;
  d := pg_get_functiondef('public.agencias_verificar()'::regprocedure);
  if position('zzz410: parceira exclui' in d) = 0 or position('zzz410: a parceira exclui um cliente novo dela' in d) = 0
     or position('zzz410: view de dono com cliente sem o termo do módulo' in d) = 0 then
    raise exception 'zzz410: agencias_verificar não recebeu as partes da zzz410.';
  end if;
end $$;
revoke all on function public.agencias_verificar() from public, anon, authenticated, service_role;
