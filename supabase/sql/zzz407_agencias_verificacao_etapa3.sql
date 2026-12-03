-- AGÊNCIAS PARCEIRAS — ETAPA 3: A VERIFICAÇÃO PROVA O MÓDULO RESTRITO, A ESCRITA, O PORTAL E AS RPCs LIBERADAS
-- Sem begin/commit próprios: o aplicador (.github/publicar/aplicar-sql.sh) envolve o arquivo numa transação e confere
-- public.agencias_exigir_isolamento() antes do commit. Pode rodar mais de uma vez. Roda depois da zzz406.
-- agencias_verificar() é corrigida NA DEFINIÇÃO QUE ESTÁ NO AR (pg_get_functiondef + substituição conferida: cada ponto
-- exatamente 1 vez, senão a migração inteira volta), como a zzz402/zzz404/zzz405/zzz406. Já trocada (marcador
-- '/* zzz407: etapa 3 */'): nada a fazer. O ensaio reaplica zzz396..zzz407: a zzz401 recria a função e as seguintes a
-- corrigem de novo, em ordem.
--
-- Fases novas, dentro do bloco sempre desfeito (raise sqlstate 'P0B7F'), depois da prova da exclusão (zzz405) e só se a
-- P_VERIF foi criada (senão: erro "etapa3 (não rodou ...)"). Qualquer exceção inesperada nelas vira o erro
-- "etapa3 (interrompida: SQLSTATE ...)" — nunca um verde. A saída ganha "etapa3", só com contagens, nomes(args),
-- booleanos e SQLSTATE (nenhum corpo de função, nenhum conteúdo de linha), mais "etapa3.tempos" (ms por fase).
--   preparo: P_VERIF passa a ter só o módulo clientes; um cliente da B7 (cb); portal: dois perfis 'cliente' da P_VERIF
--     (dono e equipe de cli_p) e um da B7 (dono de cb); uma linha de cb em cada tabela com cliente que aceite só a
--     coluna do cliente (as outras: puladas, contadas). As linhas de cli_p são as da fase do marcador (zzz404).
--   mapa: como o admin da parceira, em cada tabela com cliente — no mapa (agencias_tabelas_modulo): vê exatamente as
--     linhas dos clientes da P_VERIF (contadas como postgres) e nenhuma de cliente de outra agência; fora do mapa: 0.
--   portal: como o portal da parceira, em toda relação com cliente (tabela, view, matview; em clientes, o id),
--     count(*) filter (where cliente <> cli_p) = 0; como o portal da B7, nada de cli_p.
--   rpcs: toda security definer com a guarda da zzz406 (linha '/* agencias:cliente */') chamada com cb (demais
--     argumentos nulos) como o admin e como o portal da parceira: 42501, senão erro.
--   escrita (admin da parceira): insert em clientes sem agência cai na P_VERIF; update/delete do cb afeta 0 linhas;
--     insert em produtos com cb dá 42501.
--   sondas (pendência da tarefa 4): cliente_definir_papel pelo portal da parceira em cli_p grava o papel;
--     _cliente_avisar_b7(cli_p, ...) sem sessão (service_role) avisa o admin da P_VERIF; nenhum aviso das sondas a
--     perfil de outra agência; nada da parceira na auditoria da B7. Falha é erro (o recurso está liberado). Função de
--     sonda que não é security definer (os stubs do esboço local) é pulada e listada em sondas.puladas.

set local lock_timeout = '5s';

do $$
declare
  d text;
  a_decl constant text := 'cli_x uuid := gen_random_uuid();' || chr(10);
  a_corpo constant text := chr(10) || '    raise sqlstate ''P0B7F'';' || chr(10);
  a_saida constant text := 'exclui_estado);  /* zzz405 */';
  n_decl constant text := $v$cli_x uuid := gen_random_uuid();
  /* zzz407: etapa 3 */ cb uuid := gen_random_uuid(); cli_n uuid := gen_random_uuid(); uid_pp uuid := gen_random_uuid();
  uid_pq uuid := gen_random_uuid(); uid_bp uuid := gen_random_uuid(); e3_t timestamptz; e3_tempos jsonb := '{}';
  e3_rels oid[]; e3_cols text[]; e3_kinds text[]; e3_mapa boolean[]; e3_cli uuid[]; e3_esp bigint[]; e3_rpcs oid[];
  e3_nomes text[] := '{}'; e3_i int; e3_k int; e3_f oid; e3_persona text; e3_estado text;
  e3_n_mapa int := 0; e3_n_fora int := 0; e3_mapa_vazias int := 0; e3_linhas bigint := 0; e3_semeadas int := 0;
  e3_puladas int := 0; e3_portal int := 0; e3_n_rpcs int := 0;
  e3_ins_ok boolean; e3_ins_estado text; e3_upd bigint; e3_del bigint; e3_upd_estado text; e3_del_estado text;
  e3_prod_estado text; e3_papel_ok boolean; e3_papel_estado text; e3_aviso_ok boolean; e3_aviso_estado text;
  e3_aviso_parc boolean; e3_aviso_b7 bigint; e3_aud0 bigint; e3_aud bigint; e3_av0 bigint; e3_sonda_puladas text[] := '{}';
$v$;
  n_corpo constant text := $v$

    /* zzz407: etapa 3 — módulo restrito, portal, RPCs liberadas, escrita e sondas (veja a zzz407) */
    if criado then
      begin
        e3_t := clock_timestamp();
        perform set_config('request.jwt.claims', '', true);
        perform set_config('request.jwt.claim.sub', '', true);
        perform set_config('request.jwt.claim.role', '', true);
        perform set_config('teste.uid', '', true);
        -- preparo (como postgres)
        update public.agencias set modulos = '{clientes}' where id = ag_p;
        insert into public.clientes (id, nome, agencia_id) values (cb, marcador || '-b', b7);
        for r in select x.u, x.a from unnest(array[uid_pp, uid_pq, uid_bp], array[ag_p, ag_p, b7]) x(u, a) loop
          if exists (select 1 from pg_constraint k where k.conrelid = 'public.perfis'::regclass and k.contype = 'f'
                        and k.confrelid = to_regclass('auth.users')) then
            vals := jsonb_build_object('id', r.u);
            for cc in select a.attname, format_type(a.atttypid, a.atttypmod) as tipo from pg_attribute a
                      where a.attrelid = 'auth.users'::regclass and a.attnum > 0 and not a.attisdropped and a.attnotnull
                        and not a.atthasdef and a.attidentity = '' and a.attgenerated = '' and a.attname <> 'id' loop
              if cc.tipo not in ('text', 'character varying') and cc.tipo not like 'character varying(%' then
                raise exception 'coluna obrigatória' using errcode = 'P0B7E';
              end if;
              vals := vals || jsonb_build_object(cc.attname, 'v' || substr(md5(r.u::text || cc.attname), 1, 16));
            end loop;
            select string_agg(quote_ident(k), ', ') into cols from jsonb_object_keys(vals) k;
            execute format('insert into auth.users (%1$s) select %1$s from jsonb_populate_record(null::auth.users, $1)', cols) using vals;
            delete from public.perfis where id = r.u;
          end if;
          -- portal coerente com as CHECKs do banco real (cliente: sem eh_admin, funcao nula)
          vals := jsonb_build_object('id', r.u, 'nome', 'Verificação agências', 'papel', 'cliente', 'estado', 'ativa',
                                     'eh_admin', false, 'funcao', null, 'agencia_id', r.a);
          for cc in select a.attname, format_type(a.atttypid, a.atttypmod) as tipo from pg_attribute a
                    where a.attrelid = 'public.perfis'::regclass and a.attnum > 0 and not a.attisdropped and a.attnotnull
                      and not a.atthasdef and a.attidentity = '' and a.attgenerated = '' and not vals ? a.attname loop
            if cc.tipo not in ('text', 'character varying') and cc.tipo not like 'character varying(%' then
              raise exception 'coluna obrigatória' using errcode = 'P0B7E';
            end if;
            vals := vals || jsonb_build_object(cc.attname, 'v' || substr(md5(r.u::text || cc.attname), 1, 16));
          end loop;
          select string_agg(quote_ident(k), ', ') into cols from jsonb_object_keys(vals) k
           where exists (select 1 from pg_attribute a where a.attrelid = 'public.perfis'::regclass and a.attname = k
                            and a.attnum > 0 and not a.attisdropped);
          execute format('insert into public.perfis (%1$s) select %1$s from jsonb_populate_record(null::public.perfis, $1)', cols) using vals;
        end loop;
        insert into public.perfil_clientes (perfil_id, client_id, papel)
        values (uid_pp, cli_p, 'dono'), (uid_pq, cli_p, 'equipe'), (uid_bp, cb, 'dono');
        -- relações com cliente (em clientes, o id)
        select coalesce(array_agg(t.oid order by t.oid::regclass::text), '{}'), coalesce(array_agg(t.col order by t.oid::regclass::text), '{}'),
               coalesce(array_agg(t.relkind::text order by t.oid::regclass::text), '{}'),
               coalesce(array_agg(t.no_mapa order by t.oid::regclass::text), '{}')
          into e3_rels, e3_cols, e3_kinds, e3_mapa
          from (select c.oid, c.relkind,
                       case when c.relname = 'clientes' and c.relkind in ('r', 'p') then 'id'
                            else (select a.attname from pg_attribute a
                                   where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
                                     and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype
                                   order by a.attname = 'client_id' desc limit 1) end as col,
                       exists (select 1 from public.agencias_tabelas_modulo m where m.tabela = c.relname) as no_mapa
                  from pg_class c
                 where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm') and not c.relispartition
                   and c.relname not in ('agencias', 'b7_migracoes', 'agencias_funcoes_sem_guarda', 'agencias_funcoes_dono_postgres',
                                         'agencias_funcoes_marcador', 'agencias_tabelas_modulo')) t
         where t.col is not null;
        -- uma linha de cb em cada tabela com cliente que aceite só a coluna do cliente
        for e3_i in 1 .. cardinality(e3_rels) loop
          continue when e3_kinds[e3_i] not in ('r', 'p') or e3_cols[e3_i] = 'id';
          begin
            execute format('insert into %s (%I) values ($1)', e3_rels[e3_i]::regclass, e3_cols[e3_i]) using cb;
            e3_semeadas := e3_semeadas + 1;
          exception when others then
            e3_puladas := e3_puladas + 1;
          end;
        end loop;
        -- o esperado (como postgres): linhas dos clientes da P_VERIF em cada tabela
        select coalesce(array_agg(c.id), '{}') into e3_cli from public.clientes c where c.agencia_id = ag_p;
        e3_esp := array_fill(0::bigint, array[cardinality(e3_rels)]);
        for e3_i in 1 .. cardinality(e3_rels) loop
          continue when e3_kinds[e3_i] not in ('r', 'p');
          execute format('select count(*) from %s t where t.%I = any ($1)', e3_rels[e3_i]::regclass, e3_cols[e3_i])
            into n using e3_cli;
          e3_esp[e3_i] := n;
        end loop;
        e3_tempos := e3_tempos || jsonb_build_object('preparo', round(extract(epoch from clock_timestamp() - e3_t) * 1000));
        e3_t := clock_timestamp();

        -- mapa: como o admin da parceira (só com clientes)
        perform set_config('request.jwt.claims', json_build_object('sub', uid_p, 'role', 'authenticated')::text, true);
        perform set_config('request.jwt.claim.sub', uid_p::text, true);
        perform set_config('request.jwt.claim.role', 'authenticated', true);
        perform set_config('teste.uid', uid_p::text, true);
        execute 'set local role authenticated';
        for e3_i in 1 .. cardinality(e3_rels) loop
          continue when e3_kinds[e3_i] not in ('r', 'p');
          begin
            execute format('select count(*), count(*) filter (where t.%1$I = any ($1)),'
                           ' count(*) filter (where t.%1$I is not null and not t.%1$I = any ($1)) from %2$s t',
                           e3_cols[e3_i], e3_rels[e3_i]::regclass) into n, m, rv using e3_cli;
          exception
            when insufficient_privilege then n := 0; m := 0; rv := 0;
            when others then
              erros := erros || format('%s (SQLSTATE %s como parceira só com clientes)', e3_rels[e3_i]::regclass, sqlstate);
              n := 0; m := 0; rv := 0;
          end;
          if e3_mapa[e3_i] then
            e3_n_mapa := e3_n_mapa + 1;
            e3_linhas := e3_linhas + m;
            if e3_esp[e3_i] = 0 then e3_mapa_vazias := e3_mapa_vazias + 1; end if;
            if m <> e3_esp[e3_i] then
              erros := erros || format('%s (parceira vê %s de %s linhas dela no mapa)', e3_rels[e3_i]::regclass, m, e3_esp[e3_i]);
            end if;
            if rv > 0 then
              erros := erros || format('%s (parceira só com clientes vê %s linhas de outra agência)', e3_rels[e3_i]::regclass, rv);
            end if;
          else
            e3_n_fora := e3_n_fora + 1;
            if n > 0 then
              erros := erros || format('%s (fora do mapa, parceira só com clientes vê %s linhas)', e3_rels[e3_i]::regclass, n);
            end if;
          end if;
        end loop;
        execute 'reset role';
        e3_tempos := e3_tempos || jsonb_build_object('mapa', round(extract(epoch from clock_timestamp() - e3_t) * 1000));
        e3_t := clock_timestamp();

        -- portal: o da parceira não vê outro cliente; o da B7 não vê cli_p
        for e3_k in 1 .. 2 loop
          u := case e3_k when 1 then uid_pp else uid_bp end;
          e3_persona := case e3_k when 1 then 'portal da parceira' else 'portal da B7' end;
          perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
          perform set_config('request.jwt.claim.sub', u::text, true);
          perform set_config('request.jwt.claim.role', 'authenticated', true);
          perform set_config('teste.uid', u::text, true);
          execute 'set local role authenticated';
          for e3_i in 1 .. cardinality(e3_rels) loop
            begin
              execute format('select count(*) filter (where t.%I %s $1) from %s t', e3_cols[e3_i],
                             case e3_k when 1 then '<>' else '=' end, e3_rels[e3_i]::regclass) into rv using cli_p;
            exception
              when insufficient_privilege then rv := 0;
              when others then
                erros := erros || format('%s (SQLSTATE %s como %s)', e3_rels[e3_i]::regclass, sqlstate, e3_persona);
                rv := 0;
            end;
            if e3_k = 1 then e3_portal := e3_portal + 1; end if;
            if rv > 0 then
              erros := erros || format(case e3_k when 1 then '%s (portal da parceira vê %s linhas de outro cliente)'
                                                 else '%s (portal da B7 vê %s linhas do cliente da parceira)' end,
                                       e3_rels[e3_i]::regclass, rv);
            end if;
          end loop;
          execute 'reset role';
        end loop;
        e3_tempos := e3_tempos || jsonb_build_object('portal', round(extract(epoch from clock_timestamp() - e3_t) * 1000));
        e3_t := clock_timestamp();

        -- rpcs: as liberadas com a guarda da zzz406, chamadas com cb (demais argumentos nulos)
        select coalesce(array_agg(p.oid order by p.oid::regprocedure::text), '{}') into e3_rpcs
          from pg_proc p
         where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.pronargs >= 1 and p.proargtypes[0] = 'uuid'::regtype
           and p.prosrc ~ E'\n  perform public\\.exige_cliente_da_minha_agencia\\([[:alnum:]_]+\\); /\\* agencias:cliente \\*/\n';
        for e3_k in 1 .. 2 loop
          u := case e3_k when 1 then uid_p else uid_pp end;
          e3_persona := case e3_k when 1 then 'parceira' else 'portal da parceira' end;
          perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
          perform set_config('request.jwt.claim.sub', u::text, true);
          perform set_config('request.jwt.claim.role', 'authenticated', true);
          perform set_config('teste.uid', u::text, true);
          execute 'set local role authenticated';
          foreach e3_f in array e3_rpcs loop
            select format('select %I.%I(%s)::text', 'public', p.proname,   -- no select de cima: stable não é cortada
                          (select string_agg(case when g.i = 1 then '$1' else 'null::' || format_type(g.t, null) end, ', ' order by g.i)
                             from unnest(p.proargtypes::oid[]) with ordinality g(t, i)))
              into txt from pg_proc p where p.oid = e3_f;
            e3_estado := null;
            begin
              execute txt using cb;
            exception when others then
              e3_estado := sqlstate;
            end;
            if e3_estado is distinct from '42501' then
              erros := erros || format('%s (cliente da B7 como %s: %s)', e3_f::regprocedure, e3_persona,
                                       coalesce('SQLSTATE ' || e3_estado, 'sem erro'));
            end if;
            if e3_k = 1 then
              e3_n_rpcs := e3_n_rpcs + 1;
              e3_nomes := e3_nomes || e3_f::regprocedure::text;
            end if;
          end loop;
          execute 'reset role';
        end loop;
        perform set_config('request.jwt.claims', '', true);
        perform set_config('request.jwt.claim.sub', '', true);
        perform set_config('request.jwt.claim.role', '', true);
        perform set_config('teste.uid', '', true);
        e3_tempos := e3_tempos || jsonb_build_object('rpcs', round(extract(epoch from clock_timestamp() - e3_t) * 1000));
        e3_t := clock_timestamp();

        -- escrita: como o admin da parceira (a auditoria da B7 é contada daqui até o fim das sondas)
        select count(*) into e3_aud0 from public.auditoria za
         where za.created_at >= now()   -- só desta transação (o que a verificação criou)
           and (za.autor_id in (select p.id from public.perfis p where p.agencia_id = ag_p)
                or position(marcador in za::text) > 0 or position(cli_p::text in za::text) > 0
                or position(cli_n::text in za::text) > 0 or position(uid_pq::text in za::text) > 0);
        perform set_config('request.jwt.claims', json_build_object('sub', uid_p, 'role', 'authenticated')::text, true);
        perform set_config('request.jwt.claim.sub', uid_p::text, true);
        perform set_config('request.jwt.claim.role', 'authenticated', true);
        perform set_config('teste.uid', uid_p::text, true);
        execute 'set local role authenticated';
        begin
          insert into public.clientes (id, nome) values (cli_n, marcador || '-n');
        exception when others then
          e3_ins_estado := sqlstate;
        end;
        begin
          update public.clientes set nome = nome || '-x' where id = cb;
          get diagnostics e3_upd = row_count;
        exception
          when insufficient_privilege then e3_upd := 0;
          when others then e3_upd := 0; e3_upd_estado := sqlstate;
        end;
        begin
          delete from public.clientes where id = cb;
          get diagnostics e3_del = row_count;
        exception
          when insufficient_privilege then e3_del := 0;
          when others then e3_del := 0; e3_del_estado := sqlstate;
        end;
        begin
          insert into public.produtos (client_id) values (cb);
        exception when others then
          e3_prod_estado := sqlstate;
        end;
        execute 'reset role';
        perform set_config('request.jwt.claims', '', true);
        perform set_config('request.jwt.claim.sub', '', true);
        perform set_config('request.jwt.claim.role', '', true);
        perform set_config('teste.uid', '', true);
        e3_ins_ok := e3_ins_estado is null and exists (select 1 from public.clientes c where c.id = cli_n and c.agencia_id = ag_p);
        if not e3_ins_ok then
          erros := erros || format('insert em clientes sem agência (%s)', coalesce('SQLSTATE ' || e3_ins_estado, 'não caiu na P_VERIF'));
        end if;
        if e3_upd <> 0 or e3_upd_estado is not null then
          erros := erros || format('update de cliente da B7 como parceira (%s)', coalesce('SQLSTATE ' || e3_upd_estado, e3_upd || ' linhas'));
        end if;
        if e3_del <> 0 or e3_del_estado is not null then
          erros := erros || format('delete de cliente da B7 como parceira (%s)', coalesce('SQLSTATE ' || e3_del_estado, e3_del || ' linhas'));
        end if;
        if e3_prod_estado is distinct from '42501' then
          erros := erros || format('insert em produtos com cliente da B7 (%s)', coalesce('SQLSTATE ' || e3_prod_estado, 'sem erro'));
        end if;
        e3_tempos := e3_tempos || jsonb_build_object('escrita', round(extract(epoch from clock_timestamp() - e3_t) * 1000));
        e3_t := clock_timestamp();

        -- sondas da tarefa 4
        if (select p.prosecdef from pg_proc p where p.oid = to_regprocedure('public.cliente_definir_papel(uuid, uuid, text)')) then
          perform set_config('request.jwt.claims', json_build_object('sub', uid_pp, 'role', 'authenticated')::text, true);
          perform set_config('request.jwt.claim.sub', uid_pp::text, true);
          perform set_config('request.jwt.claim.role', 'authenticated', true);
          perform set_config('teste.uid', uid_pp::text, true);
          execute 'set local role authenticated';
          begin
            execute 'select public.cliente_definir_papel($1, $2, $3)' using cli_p, uid_pq, 'gestor';
          exception when others then
            e3_papel_estado := sqlstate;
          end;
          execute 'reset role';
          perform set_config('request.jwt.claims', '', true);
          perform set_config('request.jwt.claim.sub', '', true);
          perform set_config('request.jwt.claim.role', '', true);
          perform set_config('teste.uid', '', true);
          e3_papel_ok := e3_papel_estado is null and coalesce((select pc.papel = 'gestor' from public.perfil_clientes pc
                                                                where pc.perfil_id = uid_pq and pc.client_id = cli_p), false);
          if not e3_papel_ok then
            erros := erros || format('portal_definir_papel (%s)', coalesce('SQLSTATE ' || e3_papel_estado, 'papel não gravado'));
          end if;
        else
          e3_sonda_puladas := e3_sonda_puladas || 'portal_definir_papel'::text;
        end if;
        if (select p.prosecdef from pg_proc p where p.oid = to_regprocedure('public._cliente_avisar_b7(uuid, text, text)')) then
          select count(*) into e3_av0 from public.notificacoes zn
           where zn.destinatario_id = uid_p and position(marcador || ' sonda' in zn::text) > 0;
          execute 'set local role service_role';
          begin
            execute 'select public._cliente_avisar_b7($1, $2, $3)' using cli_p, marcador || ' sonda', 'sonda';
          exception when others then
            e3_aviso_estado := sqlstate;
          end;
          execute 'reset role';
          e3_aviso_ok := e3_aviso_estado is null;
          e3_aviso_parc := (select count(*) from public.notificacoes zn
                             where zn.destinatario_id = uid_p and position(marcador || ' sonda' in zn::text) > 0) > e3_av0;
          if not e3_aviso_ok then
            erros := erros || format('avisar_sem_sessao (SQLSTATE %s)', e3_aviso_estado);
          elsif not e3_aviso_parc then
            erros := erros || 'aviso_parceira (o aviso sem sessão não chegou ao admin da parceira)'::text;
          end if;
        else
          e3_sonda_puladas := e3_sonda_puladas || 'avisar_sem_sessao'::text;
        end if;
        -- (sempre) aviso das sondas a perfil de outra agência e linha da parceira na auditoria da B7
        select count(*) into e3_aviso_b7 from public.notificacoes zn left join public.perfis p on p.id = zn.destinatario_id
         where zn.created_at >= now() and p.agencia_id is distinct from ag_p and (position(marcador in zn::text) > 0 or position(cli_p::text in zn::text) > 0);
        select count(*) - e3_aud0 into e3_aud from public.auditoria za
         where za.created_at >= now()   -- só desta transação (o que a verificação criou)
           and (za.autor_id in (select p.id from public.perfis p where p.agencia_id = ag_p)
                or position(marcador in za::text) > 0 or position(cli_p::text in za::text) > 0
                or position(cli_n::text in za::text) > 0 or position(uid_pq::text in za::text) > 0);
        if e3_aviso_b7 > 0 then
          erros := erros || format('aviso_b7 (%s avisos da sonda a perfil de outra agência)', e3_aviso_b7);
        end if;
        if e3_aud > 0 then
          erros := erros || format('auditoria_parceira (%s linhas da parceira na auditoria da B7)', e3_aud);
        end if;
        e3_tempos := e3_tempos || jsonb_build_object('sondas', round(extract(epoch from clock_timestamp() - e3_t) * 1000));
      exception when others then
        erros := erros || format('etapa3 (interrompida: SQLSTATE %s)', sqlstate);
      end;
    else
      erros := erros || 'etapa3 (não rodou: P_VERIF não criada)'::text;
    end if;

    raise sqlstate 'P0B7F';
$v$;
  n_saida constant text := $v$exclui_estado)  /* zzz405 */
    || jsonb_build_object('etapa3', jsonb_build_object(  /* zzz407 */
         'tabelas_mapa', e3_n_mapa, 'tabelas_mapa_sem_linha', e3_mapa_vazias, 'linhas_mapa', e3_linhas,
         'tabelas_fora_mapa', e3_n_fora, 'semeadas_cb', e3_semeadas, 'puladas_cb', e3_puladas, 'portal_relacoes', e3_portal,
         'rpcs', e3_n_rpcs, 'rpcs_nomes', to_jsonb(e3_nomes),
         'escrita', jsonb_build_object('insert_cai_na_agencia', e3_ins_ok, 'insert_sqlstate', e3_ins_estado,
                                       'update_b7', e3_upd, 'update_b7_sqlstate', e3_upd_estado,
                                       'delete_b7', e3_del, 'delete_b7_sqlstate', e3_del_estado,
                                       'produtos_b7_sqlstate', e3_prod_estado),
         'sondas', jsonb_build_object('portal_definir_papel', e3_papel_ok, 'portal_definir_papel_sqlstate', e3_papel_estado,
                                      'avisar_sem_sessao', e3_aviso_ok, 'avisar_sem_sessao_sqlstate', e3_aviso_estado,
                                      'aviso_parceira', e3_aviso_parc, 'aviso_b7', e3_aviso_b7,
                                      'auditoria_parceira', e3_aud, 'puladas', to_jsonb(e3_sonda_puladas)),
         'tempos', e3_tempos));$v$;
begin
  d := pg_get_functiondef('public.agencias_verificar()'::regprocedure);
  if position('zzz406: agencias:cliente' in d) = 0 then
    raise exception 'zzz407: agencias_verificar sem as partes da zzz406 (rode a zzz406 antes).';
  end if;
  if position('/* zzz407: etapa 3 */' in d) = 0 then
    if (length(d) - length(replace(d, a_decl, ''))) / length(a_decl) <> 1
       or (length(d) - length(replace(d, a_corpo, ''))) / length(a_corpo) <> 1
       or (length(d) - length(replace(d, a_saida, ''))) / length(a_saida) <> 1 then
      raise exception 'zzz407: não achei o ponto (declaração, fim do bloco desfeito ou saída) em agencias_verificar.';
    end if;
    execute replace(replace(replace(d, a_decl, n_decl), a_corpo, n_corpo), a_saida, n_saida);
  end if;
  d := pg_get_functiondef('public.agencias_verificar()'::regprocedure);
  if position('/* zzz407: etapa 3 */' in d) = 0 or position('/* zzz407 */' in d) = 0 then
    raise exception 'zzz407: agencias_verificar não recebeu a etapa 3.';
  end if;
end $$;
revoke all on function public.agencias_verificar() from public, anon, authenticated, service_role;
