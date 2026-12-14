-- AGÊNCIAS PARCEIRAS — VERIFICAÇÃO DE VAZAMENTO (etapa 1, tarefa 7)
-- public.agencias_verificar() returns jsonb: o workflow sql chama (como postgres) depois de aplicar as migrações e
-- falha se vier "erro". Devolve {"ok": true, <contagens>} ou {"erro": [nomes], <contagens>} — só NOMES de objetos
-- e contagens; nunca corpos de função nem valores de linhas.
--
-- O que confere:
--   1) estrutura (mesmos critérios das migrações; se uma mudar, mude aqui também):
--      • zzz397: toda tabela de public (r/p, não partição, menos agencias e b7_migracoes) com RLS e a política
--        RESTRITIVA agencia_camada;  • zzz400: storage.objects com a restritiva agencia_camada;
--      • zzz398: toda view de public sem security_invoker tem o marcador '/* agencias */' (minha_sessao pode ficar
--        sem ele enquanto for só "where id = auth.uid()");
--      • zzz399: toda função alvo (security definer, executável por authenticated, não gatilho, não ajudante, não
--        sou_*, fora do FECHO das políticas/minha_sessao, não de extensão) tem a linha de guarda. Alvo SEM a guarda
--        (quebrado e pulado pela zzz399, de linguagem que não é sql/plpgsql, ou qualquer outro) é ERRO, salvo se a
--        assinatura estiver em public.agencias_funcoes_sem_guarda (criada aqui, vazia; só o dono mexe): aí sai só em
--        "sem_guarda_aceitas". A tabela fica fora da checagem de agencia_camada (RLS sem política, sem grant).
--   2) leitura de verdade, num bloco que SEMPRE é desfeito (termina em raise sqlstate 'P0B7F', capturado):
--      cria a agência P_VERIF (com os módulos da B7), um admin dela (…ff) e um cliente dela; o admin da B7 (…fe)
--      só é criado DEPOIS da passada da parceira (o "a mais" dela é exatamente o que a P_VERIF criou) (se perfis tiver FK para auth.users, cria os usuários lá também, ali dentro; coluna obrigatória sem padrão
--      que não seja texto → erro "não consegui criar usuário de verificação"; texto obrigatório sem padrão recebe
--      'v' + 16 hex, curto e seguro para CHECKs como perfis_username_formato; o admin vai com eh_admin = true e
--      funcao nula, por perfis_modelo_coerente; clientes ficam nos padrões de servico/modo/contrato). Depois, como authenticated com a
--      sessão do admin da parceira (request.jwt.claims, request.jwt.claim.sub e teste.uid do esboço local), conta
--      cada tabela/view/matview de public e storage.objects. Recusa de permissão (42501) conta zero; outro erro é
--      achado (nome + SQLSTATE). A parceira só pode ver o que é dela: o que a criação da P_VERIF acrescentou
--      (contado como postgres dentro do bloco e de novo depois de desfeito).
--      Vazamento ao contrário: como o admin da B7, em clientes, perfis e toda tabela com client_id/cliente_id
--      (legível por authenticated), nenhuma linha de cliente/perfil de parceira pode aparecer (ids tirados como
--      postgres antes). No banco real só a P_VERIF é parceira, então isso confere clientes e perfis dela (e o que
--      gatilhos criarem); as outras tabelas ficam cobertas pela checagem de estrutura.
--      Review Focus 1 (só INFORMATIVO, nunca "erro"): nessas tabelas, a contagem como admin da B7 comparada com a do
--      postgres filtrada pela B7 (cliente da B7, nulo ou órfão). Permissivas podem esconder linhas de um admin de
--      propósito (ex.: WhatsApp), então só as diferenças saem em "paridade_b7": [{tabela, ab, esperado}]. A
--      igualdade é afirmada no teste local (testes/sql/agencias-verificacao.test.sql), onde as permissivas são conhecidas.
-- Bloqueiam (vão para "erro"): parceira vê linha que não é dela; B7 vê linha de parceira; falta agencia_camada,
-- marcador ou guarda; qualquer erro que não seja 42501 numa leitura; não conseguir criar os dados de verificação.
--
-- Segurança e limites (tudo falha FECHADO — pode dar falso erro, nunca falso ok):
--   • Roda com os direitos de quem chama (security invoker), e não como security definer: o Postgres recusa
--     SET ROLE dentro de função security definer ("cannot set parameter role within security-definer function").
--     Ninguém além do dono executa (sem grant para public/anon/authenticated/service_role); o workflow chama como postgres.
--   • Os inserts de verificação (perfis, clientes, auth.users) disparam os gatilhos reais; tudo é desfeito, mas um
--     gatilho ou CHECK que recuse vira "não consegui criar usuário de verificação (SQLSTATE …[, restrição <nome>])".
--   • O "a mais" da parceira é medido em dois momentos (dentro do bloco e depois de desfeito): gravação alheia
--     simultânea numa relação que a parceira vê (clientes, perfis, agencias) pode dar falso erro.
--   • Custo: uma contagem por relação como parceira e até três por tabela de cliente (admin B7 + postgres).
-- Pode rodar mais de uma vez.

begin;
set local lock_timeout = '5s';

-- funções alvo que podem ficar SEM a guarda (decisão explícita, com motivo): vazia por padrão. Só o dono mexe
-- (RLS ligado sem política e nenhum grant); a verificação as lista em "sem_guarda_aceitas" em vez de dar erro.
-- assinatura = 'public.nome(tipos)' (comparada com to_regprocedure). Ex.:
--   insert into public.agencias_funcoes_sem_guarda (assinatura, motivo) values ('public.f(uuid)', 'quebrada; sem uso');
create table if not exists public.agencias_funcoes_sem_guarda (
  assinatura text primary key,
  motivo text not null,
  em timestamptz default now()
);
alter table public.agencias_funcoes_sem_guarda enable row level security;
revoke all on table public.agencias_funcoes_sem_guarda from public, anon, authenticated, service_role;

create or replace function public.agencias_verificar()
returns jsonb language plpgsql volatile set search_path = public, pg_catalog as $fn$
declare
  b7 constant uuid := '00000000-0000-0000-0000-0000000000b7';
  uid_p constant uuid := '00000000-0000-0000-0000-0000000000ff';
  uid_ab constant uuid := '00000000-0000-0000-0000-0000000000fe';
  ag_p constant uuid := gen_random_uuid();
  cli_p constant uuid := gen_random_uuid();
  -- iguais aos da zzz399
  ajudantes constant text[] := array['minha_agencia', 'sou_parceira', 'agencia_tem_modulo', 'cliente_da_minha_agencia',
    'exige_nao_parceira', 'meu_papel', 'posso_ver_cliente', 'agencia_livre', 'clientes_da_minha_agencia', 'cliente_orfao'];
  erros text[] := '{}'; aceitas text[] := '{}';
  fecho text[]; novos text[]; relacoes oid[]; paridade oid[]; parc_cli uuid[]; parc_perf uuid[];
  paridade_b7 jsonb := '[]'; rv bigint;
  n_tabelas int; n_views int; n_funcoes int; n_relacoes int := 0; n_paridade int := 0;
  vistos jsonb := '{}'; depois jsonb := '{}';
  fase int; u uuid; r record; cc record; n bigint; m bigint; col text; vals jsonb; cols text; criado boolean := false;
  res jsonb; restricao text;
  erro_passo text; erro_msg text; erro_tab text; erro_esq text;   -- diagnóstico curto (sem contexto nem corpo de função)
begin
  -- ===== 1) estrutura =====
  select count(*)::int,
         coalesce(array_agg(c.oid::regclass::text || ' (sem agencia_camada)' order by c.relname)
                  filter (where not c.relrowsecurity or not exists (
                    select 1 from pg_policy p where p.polrelid = c.oid and p.polname = 'agencia_camada' and not p.polpermissive)), '{}')
    into n_tabelas, novos
    from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
     and c.relname not in ('agencias', 'b7_migracoes', 'agencias_funcoes_sem_guarda');
  erros := erros || novos;

  if to_regclass('storage.objects') is not null and not exists (
       select 1 from pg_policy p where p.polrelid = 'storage.objects'::regclass and p.polname = 'agencia_camada' and not p.polpermissive) then
    erros := erros || 'storage.objects (sem agencia_camada)'::text;
  end if;

  select count(*)::int,
         coalesce(array_agg(c.oid::regclass::text || ' (view de dono sem marcador)' order by c.relname)
                  filter (where position('/* agencias */' in pg_get_viewdef(c.oid)) = 0
                            and not (c.relname = 'minha_sessao'
                                     and pg_get_viewdef(c.oid) ~* 'where\s+\(?\s*id\s*=\s*auth\.uid\(\)\s*\)?\s*;?\s*$')), '{}')
    into n_views, novos
    from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
     and not coalesce((select o.option_value::boolean from pg_options_to_table(c.reloptions) o
                        where o.option_name = 'security_invoker'), false);
  erros := erros || novos;

  -- fecho (igual à zzz399; a regex é a de pg_temp.zzz399_chamada)
  select coalesce(array_agg(distinct p.proname::text), '{}') into fecho
    from pg_proc p,
         (select coalesce(qual, '') || ' ' || coalesce(with_check, '') as t from pg_policies
          union all
          select pg_get_viewdef(to_regclass('public.minha_sessao'))) s
   where p.pronamespace = 'public'::regnamespace
     and s.t ~* ('(^|[^[:alnum:]_$])"?' || regexp_replace(p.proname, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\(');
  loop
    select array_agg(distinct p.proname::text) into novos
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and not (p.proname = any (fecho))
       and exists (select 1 from pg_proc q
                    where q.pronamespace = 'public'::regnamespace and q.proname = any (fecho)
                      and (case when q.prosqlbody is null then q.prosrc else pg_get_functiondef(q.oid) end)
                          ~* ('(^|[^[:alnum:]_$])"?' || regexp_replace(p.proname, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\('));
    exit when novos is null;
    fecho := fecho || novos;
  end loop;

  -- alvos da zzz399 (a checagem da guarda é a de pg_temp.zzz399_protegida): todo alvo SEM a guarda é erro
  -- (quebrado, de outra linguagem ou pulado por qualquer motivo), salvo se a assinatura estiver em
  -- public.agencias_funcoes_sem_guarda — então sai só em "sem_guarda_aceitas" (informativo)
  select count(*)::int,
         coalesce(array_agg(f.sig || case when f.lanname in ('plpgsql', 'sql') then ' (sem guarda)'
                                          else format(' (sem guarda; linguagem %s)', f.lanname) end
                            order by f.sig) filter (where not f.guardada and not f.aceita), '{}'),
         coalesce(array_agg(f.sig order by f.sig) filter (where not f.guardada and f.aceita), '{}')
    into n_funcoes, novos, aceitas
    from (
  select p.oid::regprocedure::text as sig, l.lanname,
         exists (select 1 from public.agencias_funcoes_sem_guarda a where to_regprocedure(a.assinatura) = p.oid) as aceita,
         case when p.prosqlbody is not null
              then pg_get_functiondef(p.oid) ~ E'\n SELECT (public\\.)?exige_nao_parceira\\(\\) AS "/\\* agencias \\*/";\n'
              when l.lanname = 'plpgsql'
              then position(E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n' in p.prosrc) > 0
              when l.lanname = 'sql'
              then left(p.prosrc, 51) = E'select public.exige_nao_parceira(); /* agencias */\n'
              else false end as guardada
    from pg_proc p join pg_language l on l.oid = p.prolang
   where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prokind in ('f', 'p')
     and p.prorettype not in ('trigger'::regtype, 'event_trigger'::regtype)
     and has_function_privilege('authenticated', p.oid, 'execute')
     and not (p.proname = any (ajudantes)) and p.proname not like 'sou\_%'
     and not (p.proname = any (fecho))
     and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
    ) f;
  erros := erros || novos;

  -- relações contadas como parceira; tabelas da paridade (coluna de cliente como na zzz397, mais clientes)
  select array_agg(c.oid order by c.relname) into relacoes from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm');
  if to_regclass('storage.objects') is not null then relacoes := relacoes || 'storage.objects'::regclass::oid; end if;
  select coalesce(array_agg(c.oid order by c.relname), '{}') into paridade from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
     and c.relname not in ('agencias', 'b7_migracoes')
     and has_table_privilege('authenticated', c.oid, 'select')
     and (c.relname = 'clientes' or exists (
       select 1 from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
          and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype));

  -- ===== 2) leitura de verdade, sempre desfeita =====
  begin
    perform set_config('lock_timeout', '5s', true);

    -- fase 1: agência P_VERIF, o admin dela (…ff) e um cliente dela, e a passada como a parceira;
    -- fase 2: o admin da B7 (…fe), criado só DEPOIS da passada da parceira (o "a mais" que ela pode ver é
    -- exatamente o que a fase 1 criou), e a passada como ele.
    for fase in 1..2 loop
      criado := false;
      u := case fase when 1 then uid_p else uid_ab end;
      begin
        erro_passo := 'agencias';
        if fase = 1 then
          insert into public.agencias (id, nome, modulos) select ag_p, 'P_VERIF', a.modulos from public.agencias a where a.id = b7;
          if not found then raise exception 'sem B7' using errcode = 'P0B7E'; end if;
        end if;

        if exists (select 1 from pg_constraint k where k.conrelid = 'public.perfis'::regclass and k.contype = 'f'
                      and k.confrelid = to_regclass('auth.users')) then
          vals := jsonb_build_object('id', u);
          for cc in select a.attname, format_type(a.atttypid, a.atttypmod) as tipo from pg_attribute a
                    where a.attrelid = 'auth.users'::regclass and a.attnum > 0 and not a.attisdropped and a.attnotnull
                      and not a.atthasdef and a.attidentity = '' and a.attgenerated = '' and a.attname <> 'id' loop
            if cc.tipo not in ('text', 'character varying') and cc.tipo not like 'character varying(%' then
              raise exception 'coluna obrigatória' using errcode = 'P0B7E';
            end if;
            vals := vals || jsonb_build_object(cc.attname, 'v' || substr(md5(u::text || cc.attname), 1, 16));
          end loop;
          select string_agg(quote_ident(k), ', ') into cols from jsonb_object_keys(vals) k;
          erro_passo := 'auth.users';
          execute format('insert into auth.users (%1$s) select %1$s from jsonb_populate_record(null::auth.users, $1)', cols) using vals;
          delete from public.perfis where id = u;   -- se um gatilho de auth.users já criou o perfil
        end if;

        erro_passo := 'perfis';
        -- admin coerente com as CHECKs do banco real (perfis_modelo_coerente: admin ⇒ eh_admin, funcao nula)
        vals := jsonb_build_object('id', u, 'nome', 'Verificação agências', 'papel', 'admin', 'estado', 'ativa',
                                   'eh_admin', true, 'funcao', null,
                                   'agencia_id', case fase when 1 then ag_p else b7 end);
        for cc in select a.attname, format_type(a.atttypid, a.atttypmod) as tipo from pg_attribute a
                  where a.attrelid = 'public.perfis'::regclass and a.attnum > 0 and not a.attisdropped and a.attnotnull
                    and not a.atthasdef and a.attidentity = '' and a.attgenerated = '' and not vals ? a.attname loop
          if cc.tipo not in ('text', 'character varying') and cc.tipo not like 'character varying(%' then
            raise exception 'coluna obrigatória' using errcode = 'P0B7E';
          end if;
          vals := vals || jsonb_build_object(cc.attname, 'v' || substr(md5(u::text || cc.attname), 1, 16));
        end loop;
        select string_agg(quote_ident(k), ', ') into cols from jsonb_object_keys(vals) k
         where exists (select 1 from pg_attribute a where a.attrelid = 'public.perfis'::regclass and a.attname = k
                          and a.attnum > 0 and not a.attisdropped);
        execute format('insert into public.perfis (%1$s) select %1$s from jsonb_populate_record(null::public.perfis, $1)', cols) using vals;

        erro_passo := 'clientes';
        if fase = 1 then
          insert into public.clientes (id, nome, agencia_id) values (cli_p, 'P_VERIF', ag_p);
        end if;
        criado := true;
      exception when others then
        get stacked diagnostics restricao = constraint_name, erro_msg = message_text, erro_tab = table_name, erro_esq = schema_name;
        erros := erros || format('não consegui criar usuário de verificação (SQLSTATE %s%s) [fase %s, passo %s%s: %s]', sqlstate,
                                 case when coalesce(restricao, '') <> '' then ', restrição ' || restricao else '' end,
                                 fase, erro_passo,
                                 case when coalesce(erro_tab, '') <> '' then ', tabela ' || concat_ws('.', nullif(erro_esq, ''), erro_tab) else '' end,
                                 left(split_part(erro_msg, chr(10), 1), 160));
      end;
      exit when not criado;

      if fase = 1 then
        -- como o admin da parceira
        perform set_config('request.jwt.claims', json_build_object('sub', uid_p, 'role', 'authenticated')::text, true);
        perform set_config('request.jwt.claim.sub', uid_p::text, true);
        perform set_config('request.jwt.claim.role', 'authenticated', true);
        perform set_config('teste.uid', uid_p::text, true);
        execute 'set local role authenticated';
        for r in select x as oid from unnest(relacoes) x loop
          begin
            execute format('select count(*) from %s', r.oid::regclass) into n;
          exception
            when insufficient_privilege then n := 0;
            when others then
              erros := erros || format('%s (SQLSTATE %s como parceira)', r.oid::regclass, sqlstate);
              n := 0;
          end;
          n_relacoes := n_relacoes + 1;
          if n > 0 then vistos := vistos || jsonb_build_object(r.oid::regclass::text, n); end if;
        end loop;
        execute 'reset role';
        perform set_config('request.jwt.claims', '', true);
        perform set_config('request.jwt.claim.sub', '', true);
        perform set_config('request.jwt.claim.role', '', true);
        perform set_config('teste.uid', '', true);

        -- o que existe (como postgres) com a P_VERIF criada, nas relações que a parceira viu
        for r in select k from jsonb_object_keys(vistos) k loop
          execute format('select count(*) from %s', r.k) into n;
          depois := depois || jsonb_build_object(r.k, n);
        end loop;
      else
        -- admin da B7: nenhuma linha de parceira (bloqueia) e paridade com o postgres filtrado pela B7 (informativo)
        select coalesce(array_agg(id), '{}') into parc_cli from public.clientes where agencia_id <> b7;
        select coalesce(array_agg(id), '{}') into parc_perf from public.perfis where agencia_id <> b7;
        perform set_config('request.jwt.claims', json_build_object('sub', uid_ab, 'role', 'authenticated')::text, true);
        perform set_config('request.jwt.claim.sub', uid_ab::text, true);
        perform set_config('request.jwt.claim.role', 'authenticated', true);
        perform set_config('teste.uid', uid_ab::text, true);
        execute 'set local role authenticated';
        begin
          select count(*) into rv from public.perfis where id = any (parc_perf);
        exception
          when insufficient_privilege then rv := 0;
          when others then erros := erros || format('perfis (SQLSTATE %s como admin B7)', sqlstate); rv := 0;
        end;
        execute 'reset role';
        perform set_config('request.jwt.claims', '', true);
        perform set_config('request.jwt.claim.sub', '', true);
        perform set_config('request.jwt.claim.role', '', true);
        perform set_config('teste.uid', '', true);
        if rv > 0 then erros := erros || format('perfis (admin B7 vê %s linhas de parceira)', rv); end if;

        for r in select x as oid from unnest(paridade) x loop
          select a.attname into col from pg_attribute a
           where a.attrelid = r.oid and a.attnum > 0 and not a.attisdropped
             and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
           order by a.attname = 'client_id' desc limit 1;
          perform set_config('request.jwt.claims', json_build_object('sub', uid_ab, 'role', 'authenticated')::text, true);
          perform set_config('request.jwt.claim.sub', uid_ab::text, true);
          perform set_config('request.jwt.claim.role', 'authenticated', true);
          perform set_config('teste.uid', uid_ab::text, true);
          execute 'set local role authenticated';
          begin
            execute format('select count(*), count(*) filter (where t.%I = any ($1)) from %s t',
                           coalesce(col, 'id'), r.oid::regclass) into n, rv using parc_cli;
          exception
            when insufficient_privilege then n := null; rv := 0;
            when others then
              erros := erros || format('%s (SQLSTATE %s como admin B7)', r.oid::regclass, sqlstate);
              n := null; rv := 0;
          end;
          execute 'reset role';
          perform set_config('request.jwt.claims', '', true);
          perform set_config('request.jwt.claim.sub', '', true);
          perform set_config('request.jwt.claim.role', '', true);
          perform set_config('teste.uid', '', true);
          if r.oid = 'public.clientes'::regclass then
            execute format('select count(*) from %s t where t.agencia_id = $1', r.oid::regclass) into m using b7;
          else
            execute format('select count(*) from %s t where not exists (select 1 from public.clientes c'
                           ' where c.id = t.%I and c.agencia_id <> $1)', r.oid::regclass, col) into m using b7;
          end if;
          n_paridade := n_paridade + 1;
          if rv > 0 then
            erros := erros || format('%s (admin B7 vê %s linhas de parceira)', r.oid::regclass, rv);
          end if;
          if n is not null and n <> m then
            paridade_b7 := paridade_b7 || jsonb_build_object('tabela', r.oid::regclass::text, 'ab', n, 'esperado', m);
          end if;
          col := null;
        end loop;
      end if;
    end loop;

    raise sqlstate 'P0B7F';
  exception when sqlstate 'P0B7F' then
    null;
  end;

  -- ===== 3) desfeito: a parceira só podia ver o que a criação da P_VERIF acrescentou =====
  -- (minha_sessao só-de-quem-chama, como na zzz398/zzz399, devolve a própria linha da parceira: 1 a mais)
  for r in select key as k, value::bigint as v from jsonb_each_text(vistos) loop
    execute format('select count(*) from %s', r.k) into n;
    m := greatest((depois ->> r.k)::bigint - n, 0);
    if r.k = 'minha_sessao'
       and pg_get_viewdef('public.minha_sessao'::regclass) ~* 'where\s+\(?\s*id\s*=\s*auth\.uid\(\)\s*\)?\s*;?\s*$' then
      m := m + 1;
    end if;
    if r.v > m then
      erros := erros || format('%s (parceira vê %s linhas que não são dela)', r.k, r.v - m);
    end if;
  end loop;

  res := jsonb_build_object('tabelas', n_tabelas, 'views_de_dono', n_views, 'funcoes_alvo', n_funcoes,
    'relacoes_contadas', n_relacoes, 'paridade_conferidas', n_paridade, 'paridade_b7', paridade_b7,
    'sem_guarda_aceitas', to_jsonb(aceitas));
  if cardinality(erros) > 0 then
    return jsonb_build_object('erro', to_jsonb(erros)) || res;
  end if;
  return jsonb_build_object('ok', true) || res;
end $fn$;

revoke all on function public.agencias_verificar() from public, anon, authenticated, service_role;

commit;
