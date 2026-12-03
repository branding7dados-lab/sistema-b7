-- Varredura SOMENTE LEITURA (catálogo) do código que roda como dono e toca dados de cliente. Só NOMES: nunca traz corpo de função
-- nem comando de cron inteiro. Devolve UMA linha com UMA coluna, "varredura" (json). Usado por .github/workflows/inventario.yml (varredura=true).
--   funcoes : funções de public cujo corpo cita "clientes" ou tabela com client_id/cliente_id uuid; guardada = tem /* agencias */
--   cron    : por job do pg_cron, os nomes de função de public extraídos do comando ([] se não houver pg_cron)
--   gatilhos: gatilhos das tabelas com cliente
--   donos   : dono de cada função de "funcoes" e se o papel dele ignora RLS
with tc as (   -- tabelas com cliente (mesma regra da zzz397)
  select c.oid, c.relname::text as nome
    from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not c.relispartition
     and (c.relname = 'clientes'
          or exists (select 1 from pg_attribute a
                      where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
                        and a.attname in ('client_id', 'cliente_id') and a.atttypid = 'uuid'::regtype))
), fn as (
  select pr.oid, pr.proname::text as nome, pg_get_function_identity_arguments(pr.oid) as args,
         pr.prosecdef as definer, position('/* agencias */' in pr.prosrc) > 0 as guardada,
         (select array_agg(tc.nome order by tc.nome) from tc where pr.prosrc ~* ('\m' || tc.nome || '\M')) as tabelas,
         pr.proowner
    from pg_proc pr
   where pr.pronamespace = 'public'::regnamespace and pr.prokind = 'f'
     and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = pr.oid and d.deptype = 'e')
), alvo as (select * from fn where tabelas is not null)
select json_build_object(
  'funcoes', (select coalesce(json_agg(json_build_object('nome', nome, 'args', args, 'definer', definer,
                                                         'guardada', guardada, 'tabelas', to_json(tabelas))
                                       order by nome, args), '[]'::json) from alvo),
  'cron', case when to_regclass('cron.job') is null then '[]'::json else
    (xpath('/row/j/text()', query_to_xml($q$
      select coalesce(json_agg(json_build_object('job', coalesce(j.jobname, j.jobid::text), 'funcoes', to_json(f.nomes)) order by j.jobname), '[]'::json)::text as j
        from cron.job j
        cross join lateral (
          select coalesce(array_agg(distinct m.nome order by m.nome), '{}') as nomes
            from (select lower((x)[1]) as nome from regexp_matches(j.command, 'public\.([a-z_0-9]+)\s*\(', 'gi') as x
                  union
                  select lower((x)[1]) from regexp_matches(j.command, 'select\s+([a-z_0-9]+)\s*\(', 'gi') as x) m
           where exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = m.nome)
        ) f
    $q$, false, true, '')))[1]::text::json end,
  'gatilhos', (select coalesce(json_agg(g order by g.tabela, g.gatilho), '[]'::json) from (
      select tc.nome as tabela, t.tgname::text as gatilho, p.proname::text as funcao
        from pg_trigger t join tc on tc.oid = t.tgrelid join pg_proc p on p.oid = t.tgfoid
       where not t.tgisinternal) g),
  'donos', (select coalesce(json_agg(json_build_object('funcao', a.nome || '(' || a.args || ')', 'dono', r.rolname::text,
                                                       'bypassrls', r.rolbypassrls) order by a.nome, a.args), '[]'::json)
              from alvo a join pg_roles r on r.oid = a.proowner)
) as varredura;
