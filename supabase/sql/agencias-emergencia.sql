-- AGÊNCIAS PARCEIRAS — DESTRAVA DE EMERGÊNCIA (NÃO é migração: nunca roda sozinho; não tem prefixo zzz)
-- Só à mão, no editor SQL do Supabase, com o OK do Yury, se a camada das agências (zzz397..zzz400) estiver
-- atrapalhando a B7 ou o portal e não der para esperar uma correção. Ver supabase/sql/AGENCIAS.md (Runbook).
--
-- O que faz (numa transação; qualquer erro desfaz tudo):
--   1) tira a política restritiva agencia_camada (e as agencia_camada_*) de toda tabela de public e de storage.objects;
--      agencia_legado (permissiva "true" que a zzz397 pôs junto com o RLS em tabela que não tinha RLS) sai só
--      onde é a ÚNICA política que sobrou — aí o RLS é desligado de novo, como era antes. Onde alguém já
--      acrescentou outra política, ela fica (com camada fora, "true" para todos = mesmo efeito de sem RLS);
--   2) tira a linha de guarda da zzz399 de toda função de public que a tem (as três formas: plpgsql, sql em texto
--      e BEGIN ATOMIC — a forma RETURN fica como BEGIN ATOMIC … RETURN …; END, equivalente). Cabeçalho, dono e
--      grants ficam (create or replace);
--   3) desembrulha as views da zzz398 (volta a consulta de dentro). Se uma não puder ser desembrulhada, ela fica
--      embrulhada (notice só com o nome): é seguro — para a B7, o portal e anon o filtro deixa passar tudo o que
--      não é de parceira, que é tudo o que existe enquanto não houver parceira.
-- O que NÃO desfaz: a tabela agencias, as colunas agencia_id, os ajudantes (minha_agencia, sou_parceira…,
-- exige_nao_parceira), o "and not sou_parceira()" de sou_admin_pleno e a public.agencias_verificar() (zzz401).
-- Nada disso muda o que a B7 vê. Depois disto a agencias_verificar() dá erro (é o esperado): o passo
-- "Verificar isolamento das agências" do workflow sql fica vermelho até uma migração nova repor a camada.
--
-- SE HOUVER AGÊNCIA PARCEIRA CADASTRADA, o script para: sem a camada, a parceira passaria a ver dados da B7.
-- Só com decisão explícita do Yury, descomente a linha "set local agencias.emergencia_com_parceiras" abaixo.
--
-- Nada é impresso além de nomes e contagens (nenhum corpo de função ou definição de view).

begin;
set local lock_timeout = '5s';
-- set local agencias.emergencia_com_parceiras = 'sim';

do $$
declare
  b7 constant uuid := '00000000-0000-0000-0000-0000000000b7';
  linha_plpgsql constant text := E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n';
  linha_sql constant text := E'select public.exige_nao_parceira(); /* agencias */\n';
  atom_re constant text := E'\n SELECT (public\\.)?exige_nao_parceira\\(\\) AS "/\\* agencias \\*/";';
  fim_view constant text := E') agencias_v\n  WHERE ((''/* agencias */''::text IS NOT NULL)';
  r record; def text; corpo text; cab text; dq text; tag text; novo text; opcoes text; ini int; fim int;
  n_camada int := 0; n_legado int := 0; n_funcoes int := 0; n_views int := 0; embrulhadas text[] := '{}';
begin
  if to_regclass('public.agencias') is not null
     and exists (select 1 from public.agencias where id <> b7)
     and coalesce(current_setting('agencias.emergencia_com_parceiras', true), '') <> 'sim' then
    raise exception 'agencias-emergencia: há agência parceira cadastrada (sem a camada ela veria dados da B7). Nada foi mudado.';
  end if;

  -- 1) políticas
  -- (agencia_camada e as complementares agencia_camada_*, ex.: agencia_camada_apagar da zzz402 em sistema_config)
  for r in select n.nspname, c.relname, p.polname from pg_policy p join pg_class c on c.oid = p.polrelid
             join pg_namespace n on n.oid = c.relnamespace
            where (p.polname = 'agencia_camada' or p.polname like 'agencia\_camada\_%') and n.nspname in ('public', 'storage')
            order by 1, 2, 3 loop
    execute format('drop policy %I on %I.%I', r.polname, r.nspname, r.relname);
    n_camada := n_camada + 1;
  end loop;
  for r in select c.relname from pg_class c join pg_policy p on p.polrelid = c.oid
            where c.relnamespace = 'public'::regnamespace and p.polname = 'agencia_legado'
              and not exists (select 1 from pg_policy q where q.polrelid = c.oid and q.polname <> 'agencia_legado')
            order by 1 loop
    execute format('drop policy agencia_legado on public.%I', r.relname);
    execute format('alter table public.%I disable row level security', r.relname);
    n_legado := n_legado + 1;
  end loop;

  -- 2) guardas (mesmas linhas exatas da zzz399)
  for r in select p.oid, p.oid::regprocedure::text as sig, l.lanname, p.prokind, p.prosqlbody is not null as atom
             from pg_proc p join pg_language l on l.oid = p.prolang
            where p.pronamespace = 'public'::regnamespace and l.lanname in ('plpgsql', 'sql')
              and p.proname <> 'agencias_verificar'
              and case when p.prosqlbody is not null then pg_get_functiondef(p.oid) ~ atom_re
                       when l.lanname = 'plpgsql' then position(linha_plpgsql in p.prosrc) > 0
                       else left(p.prosrc, 51) = linha_sql end
            order by 2 loop
    def := pg_get_functiondef(r.oid);
    if r.atom then
      novo := regexp_replace(def, atom_re, '');
    else
      select p.prosrc into corpo from pg_proc p where p.oid = r.oid;
      dq := '$' || case when r.prokind = 'p' then 'procedure' else 'function' end;
      while position(dq in corpo) > 0 loop dq := dq || 'x'; end loop;
      dq := dq || '$';
      if right(def, length(dq || corpo || dq) + 4) <> 'AS ' || dq || corpo || dq || E'\n' then
        raise exception 'agencias-emergencia: definição inesperada em %', r.sig;
      end if;
      cab := left(def, length(def) - length(dq || corpo || dq) - 4);
      if r.lanname = 'plpgsql' then
        corpo := replace(corpo, linha_plpgsql, '');
      else
        corpo := substr(corpo, length(linha_sql) + 1);
      end if;
      tag := '$emergencia$';
      while position(tag in corpo) > 0 loop tag := '$emergencia' || md5(tag) || '$'; end loop;
      novo := cab || 'AS ' || tag || corpo || tag;
    end if;
    begin
      execute novo;
    exception when others then
      raise exception 'agencias-emergencia: não consegui tirar a guarda de % (SQLSTATE %)', r.sig, sqlstate;
    end;
    if position('/* agencias */' in pg_get_functiondef(r.oid)) > 0 then
      raise exception 'agencias-emergencia: a guarda continua em %', r.sig;
    end if;
    n_funcoes := n_funcoes + 1;
  end loop;

  -- 3) views embrulhadas pela zzz398: SELECT <colunas> FROM ( <consulta de dentro> ) agencias_v WHERE (('/* agencias */'…
  for r in select c.oid, c.relname, c.reloptions from pg_class c
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
              and position('/* agencias */' in pg_get_viewdef(c.oid)) > 0
            order by c.relname loop
    def := pg_get_viewdef(r.oid);
    ini := position(E'\n   FROM ( ' in def);
    fim := length(def) - position(reverse(fim_view) in reverse(def)) - length(fim_view) + 2;   -- última ocorrência
    -- antes do FROM de fora só vem a lista de colunas (nomes simples, sem parênteses)
    if ini = 0 or left(def, ini - 1) !~ '^\s*SELECT\s' or position('(' in left(def, ini - 1)) > 0
       or position(fim_view in def) = 0 or fim <= ini then
      embrulhadas := embrulhadas || r.relname::text;
      continue;
    end if;
    opcoes := case when r.reloptions is null then '' else format(' with (%s)', array_to_string(r.reloptions, ', ')) end;
    begin
      execute format('create or replace view public.%I%s as %s', r.relname, opcoes,
                     substr(def, ini + length(E'\n   FROM ( '), fim - ini - length(E'\n   FROM ( ')));
      if position('/* agencias */' in pg_get_viewdef(r.oid)) > 0 then raise exception 'ainda embrulhada' using errcode = 'P0B7E'; end if;
      n_views := n_views + 1;
    exception when others then
      embrulhadas := embrulhadas || format('%s (SQLSTATE %s)', r.relname, sqlstate);
    end;
  end loop;

  raise notice 'agencias-emergencia: agencia_camada removida de % tabela(s); agencia_legado de % (RLS desligado de novo); guarda tirada de % função(ões); % view(s) desembrulhada(s)',
    n_camada, n_legado, n_funcoes, n_views;
  if cardinality(embrulhadas) > 0 then
    raise notice 'agencias-emergencia: views que ficaram embrulhadas (seguro para a B7): %', array_to_string(embrulhadas, ', ');
  end if;
end $$;

commit;
