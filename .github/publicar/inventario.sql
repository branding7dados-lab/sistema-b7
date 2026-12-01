-- Inventário SOMENTE LEITURA do banco real (catálogo do Postgres): tabelas, RLS, políticas, views e funções.
-- Não lê dados das tabelas e não traz corpo de função (só a definição das views, que o esboço local precisa).
-- Devolve UMA linha com UMA coluna, "inventario" (json). Usado por .github/workflows/inventario.yml.
select json_build_object(
  'tabelas', (
    select coalesce(json_agg(t order by t.nome), '[]'::json) from (
      select c.relname::text as nome,
             c.relrowsecurity as rls,
             (select coalesce(json_agg(json_build_object(
                'nome', a.attname::text,
                'tipo', format_type(a.atttypid, a.atttypmod),
                'nulo', not a.attnotnull,
                'padrao', pg_get_expr(d.adbin, d.adrelid)
              ) order by a.attname), '[]'::json)
                from pg_attribute a
                left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
               where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped) as colunas,
             exists (select 1 from pg_attribute a
                      where a.attrelid = c.oid and a.attname = 'client_id' and a.attnum > 0 and not a.attisdropped) as tem_client_id
        from pg_class c
        join pg_namespace n on n.oid = c.relnamespace
       where n.nspname = 'public' and c.relkind in ('r', 'p')
    ) t
  ),
  'politicas', (
    select coalesce(json_agg(p order by p.tabela, p.nome), '[]'::json) from (
      select pl.tablename::text as tabela,
             pl.policyname::text as nome,
             (pl.permissive = 'PERMISSIVE') as permissiva,
             pl.cmd::text as comando,
             to_json(pl.roles) as papeis,
             (select coalesce(json_agg(f.proname order by f.proname), '[]'::json)
                from (select distinct pr.proname::text as proname
                        from pg_proc pr join pg_namespace pn on pn.oid = pr.pronamespace
                       where pn.nspname = 'public'
                         and (position(pr.proname || '(' in coalesce(pl.qual, '')) > 0
                           or position(pr.proname || '(' in coalesce(pl.with_check, '')) > 0)) f) as usa_funcoes
        from pg_policies pl
       where pl.schemaname = 'public'
    ) p
  ),
  'views', (
    select coalesce(json_agg(v order by v.nome), '[]'::json) from (
      select c.relname::text as nome,
             coalesce(c.reloptions @> array['security_invoker=true'], false)
               or coalesce(c.reloptions @> array['security_invoker=on'], false) as invoker,
             (select coalesce(json_agg(a.attname::text order by a.attnum), '[]'::json)
                from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped) as colunas,
             pg_get_viewdef(c.oid, true) as definicao
        from pg_class c
        join pg_namespace n on n.oid = c.relnamespace
       where n.nspname = 'public' and c.relkind = 'v'
    ) v
  ),
  'funcoes', (
    select coalesce(json_agg(f order by f.nome, f.args), '[]'::json) from (
      select pr.proname::text as nome,
             pg_get_function_identity_arguments(pr.oid) as args,
             pg_get_function_result(pr.oid) as retorno,
             l.lanname::text as linguagem,
             pr.prosecdef as definer,
             case pr.provolatile when 'i' then 'immutable' when 's' then 'stable' else 'volatile' end as volatilidade,
             has_function_privilege('authenticated', pr.oid, 'execute') as exec_authenticated,
             has_function_privilege('anon', pr.oid, 'execute') as exec_anon,
             exists (select 1 from pg_policies pl
                      where pl.schemaname in ('public', 'storage')
                        and (position(pr.proname || '(' in coalesce(pl.qual, '')) > 0
                          or position(pr.proname || '(' in coalesce(pl.with_check, '')) > 0)) as em_politica
        from pg_proc pr
        join pg_namespace n on n.oid = pr.pronamespace
        join pg_language l on l.oid = pr.prolang
       where n.nspname = 'public' and pr.prokind = 'f'
         and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = pr.oid and d.deptype = 'e')
    ) f
  ),
  'storage_politicas', (
    select coalesce(json_agg(s order by s.nome), '[]'::json) from (
      select pl.policyname::text as nome,
             pl.cmd::text as comando,
             substring(coalesce(pl.qual, '') || ' ' || coalesce(pl.with_check, '') from 'bucket_id = ''([^'']+)''') as bucket_hint
        from pg_policies pl
       where pl.schemaname = 'storage' and pl.tablename = 'objects'
    ) s
  )
) as inventario;
