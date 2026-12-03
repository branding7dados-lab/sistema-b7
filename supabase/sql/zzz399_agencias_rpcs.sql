-- AGÊNCIAS PARCEIRAS — GUARDA NAS RPCs SECURITY DEFINER (etapa 1, tarefa 5)
-- Função de public que é security definer, executável por authenticated, não é de gatilho, não é ajudante
-- de agência/papel e não está no FECHO das políticas ganha como primeira instrução a guarda
-- public.exige_nao_parceira() (recusa quem é de parceira com 42501; B7, portal e anon passam como antes).
--   FECHO: funções chamadas em qualquer política (pg_policies, todos os schemas) ou na view public.minha_sessao
--   (a parceira precisa dela para entrar, na etapa 2), mais toda função de public chamada ("nome(") no corpo
--   de uma que já está no fecho, até parar de crescer. Guardar essas faria o RLS da parceira dar ERRO em vez de
--   devolver zero linhas. Os nomes do fecho saem num notice.
-- A guarda é UMA linha exata, com o marcador /* agencias */:
--   plpgsql: um DECLARE a mais logo ANTES do primeiro BEGIN de topo (depois do rótulo/declare, se houver; achado por
--            varredura que pula strings, comentários, identificadores entre aspas e dollar quotes):
--            E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n'
--            O inicializador roda antes de o bloco instalar o EXCEPTION dele: nem um "when others" de topo engole a recusa.
--   sql com corpo em texto (primeira instrução):           E'select public.exige_nao_parceira(); /* agencias */\n'
--   sql com corpo padrão (BEGIN ATOMIC; a forma RETURN vira BEGIN ATOMIC ... RETURN ...; END, equivalente):
--                                                           E'\n SELECT public.exige_nao_parceira() AS "/* agencias */";'
-- O corpo é trocado com create or replace (cabeçalho de pg_get_functiondef intacto: SET, SECURITY DEFINER,
-- volatilidade, parallel, cost, rows, strict; dono e grants ficam). Depois confere a linha; sem ela, exceção
-- (a migração inteira volta). Função que já tem a linha exata é pulada. Pode rodar mais de uma vez.
-- Antes de trocar, a definição ATUAL é reexecutada num subbloco: se já falha com erro de COMPILAÇÃO/DEFINIÇÃO
-- (42P01, 42703, 42704, 42883, 42P13, 0A000, 42601 — função quebrada, ex.: %TYPE de coluna que sumiu), a função é
-- pulada com notice (nome(args) + SQLSTATE) — ela já não roda para ninguém. Qualquer outro erro (lock, timeout,
-- deadlock, permissão, interno…) sobe e a migração inteira volta: nada fica sem guarda por erro passageiro.
-- A zzz401 trata toda função alvo sem guarda como erro, salvo se listada em public.agencias_funcoes_sem_guarda.
-- O resumo (contagens e NOMES) fica em current_setting('zzz399.resultado') até o fim da transação (usado pelo ensaio).
-- Dono de função protegida que não executa exige_nao_parceira() ganha esse grant (só ele; notice).
-- Nenhum corpo é impresso: notices e erros só trazem nome(args) e SQLSTATE.
--
-- REVERSÃO (migração futura, sem depender de corpos impressos): para cada função com '/* agencias */',
--   plpgsql:     prosrc := regexp_replace(prosrc,
--                  E'declare _guarda_parceira boolean := public\\.exige_nao_parceira\\(\\) is null; /\\* agencias \\*/\n', '')
--   sql:
--                prosrc := regexp_replace(prosrc, E'^select public\\.exige_nao_parceira\\(\\); /\\* agencias \\*/\n', '')
--                e recria com o cabeçalho de pg_get_functiondef (como abaixo);
--   BEGIN ATOMIC: def := regexp_replace(pg_get_functiondef(oid),
--                        E'\n SELECT (public\\.)?exige_nao_parceira\\(\\) AS "/\\* agencias \\*/";', ''); execute def;
--                (opcional, forma RETURN: E'\nBEGIN ATOMIC\n RETURN ([^\n]*);\nEND\n$' -> E'\nRETURN \\1\n').

begin;
set local lock_timeout = '5s';

-- regex de chamada a uma função pelo nome ("nome(", com ou sem schema/aspas)
create or replace function pg_temp.zzz399_chamada(n text) returns text language sql immutable as $$
  select '(^|[^[:alnum:]_$])"?' || regexp_replace(n, '([^[:alnum:]_])', '\\\1', 'g') || '"?[[:space:]]*\('
$$;

-- varre um corpo plpgsql: posição do primeiro caractere do primeiro BEGIN fora de comentários (-- e /* */
-- aninhados), strings ('', E'' com \), identificadores "..." e dollar quotes — o BEGIN do bloco de topo (antes
-- dele só há rótulo, diretivas # e declarações, que não têm BEGIN). Fica em pg_temp até o fim da sessão.
create or replace function pg_temp.zzz399_inicio(src text) returns int
language plpgsql immutable as $$
declare
  c text[] := regexp_split_to_array(src, '');
  n int := coalesce(array_length(c, 1), 0);
  i int := 1; j int; k int; aninh int; tag text; esc boolean;
begin
  while i <= n loop
    if c[i] = '-' and i < n and c[i + 1] = '-' then
      while i <= n and c[i] <> E'\n' loop i := i + 1; end loop;
    elsif c[i] = '/' and i < n and c[i + 1] = '*' then
      aninh := 1; i := i + 2;
      while i <= n and aninh > 0 loop
        if c[i] = '/' and i < n and c[i + 1] = '*' then aninh := aninh + 1; i := i + 2;
        elsif c[i] = '*' and i < n and c[i + 1] = '/' then aninh := aninh - 1; i := i + 2;
        else i := i + 1; end if;
      end loop;
    elsif c[i] = '''' then
      esc := i > 1 and c[i - 1] in ('E', 'e') and (i = 2 or c[i - 2] !~ '[[:alnum:]_$]');
      i := i + 1;
      while i <= n loop
        if esc and c[i] = '\' then i := i + 2;
        elsif c[i] = '''' and i < n and c[i + 1] = '''' then i := i + 2;
        elsif c[i] = '''' then i := i + 1; exit;
        else i := i + 1; end if;
      end loop;
    elsif c[i] = '"' then
      i := i + 1;
      while i <= n loop
        if c[i] = '"' and i < n and c[i + 1] = '"' then i := i + 2;
        elsif c[i] = '"' then i := i + 1; exit;
        else i := i + 1; end if;
      end loop;
    elsif c[i] = '$' and (i = 1 or c[i - 1] !~ '[[:alnum:]_$]') and i < n and c[i + 1] ~ '[[:alpha:]_$]' then
      j := i + 1;
      while j <= n and c[j] ~ '[[:alnum:]_]' loop j := j + 1; end loop;
      if j <= n and c[j] = '$' then
        tag := array_to_string(c[i:j], '');
        k := position(tag in substr(src, j + 1));
        i := case when k = 0 then n + 1 else j + k + length(tag) end;
      else
        i := i + 1;
      end if;
    elsif c[i] ~ '[[:alpha:]_]' then
      j := i;
      while j <= n and c[j] ~ '[[:alnum:]_$]' loop j := j + 1; end loop;
      if lower(array_to_string(c[i:j - 1], '')) = 'begin' then return i; end if;
      i := j;
    else
      i := i + 1;
    end if;
  end loop;
  return null;
end $$;

-- a função já tem a guarda (linha exata da linguagem dela)?
create or replace function pg_temp.zzz399_protegida(f oid) returns boolean language sql stable as $$
  select case when p.prosqlbody is not null
              then pg_get_functiondef(p.oid) ~ E'\n SELECT (public\\.)?exige_nao_parceira\\(\\) AS "/\\* agencias \\*/";\n'
              when l.lanname = 'plpgsql'
              then position(E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n' in p.prosrc) > 0
              when l.lanname = 'sql'
              then left(p.prosrc, 51) = E'select public.exige_nao_parceira(); /* agencias */\n'
              else false end
    from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = f
$$;

do $$
declare
  ajudantes constant text[] := array['minha_agencia', 'sou_parceira', 'agencia_tem_modulo', 'cliente_da_minha_agencia',
    'exige_nao_parceira', 'meu_papel', 'posso_ver_cliente', 'agencia_livre', 'clientes_da_minha_agencia', 'cliente_orfao'];
  linha_plpgsql constant text := E'declare _guarda_parceira boolean := public.exige_nao_parceira() is null; /* agencias */\n';
  linha_sql constant text := E'select public.exige_nao_parceira(); /* agencias */\n';
  linha_atom constant text := E' SELECT public.exige_nao_parceira() AS "/* agencias */";\n';
  fecho text[]; novos text[]; protegidas text[] := '{}'; quebradas text[] := '{}'; outras text[] := '{}';
  donos text[] := '{}'; alheias text[];
  r record; def text; cab text; corpo text; dq text; tag text; novo text; ini int; quebrada boolean;
begin
  -- 1) fecho das políticas e de minha_sessao
  select coalesce(array_agg(distinct p.proname::text), '{}') into fecho
    from pg_proc p,
         (select coalesce(qual, '') || ' ' || coalesce(with_check, '') as t from pg_policies
          union all
          select pg_get_viewdef(to_regclass('public.minha_sessao'))) s
   where p.pronamespace = 'public'::regnamespace and s.t ~* pg_temp.zzz399_chamada(p.proname);
  loop
    select array_agg(distinct p.proname::text) into novos
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and not (p.proname = any (fecho))
       and exists (select 1 from pg_proc q
                    where q.pronamespace = 'public'::regnamespace and q.proname = any (fecho)
                      and (case when q.prosqlbody is null then q.prosrc else pg_get_functiondef(q.oid) end)
                          ~* pg_temp.zzz399_chamada(p.proname));
    exit when novos is null;
    fecho := fecho || novos;
  end loop;
  raise notice 'zzz399: fora da guarda por política/minha_sessao (%): %', cardinality(fecho),
    (select string_agg(x, ', ' order by x) from unnest(fecho) x);

  -- 2) alvos
  create temp table zzz399_alvos on commit drop as
  select p.oid, p.oid::regprocedure::text as sig, l.lanname, p.prokind, p.prosqlbody is not null as atom,
         pg_has_role(current_user, p.proowner, 'USAGE') as posso
    from pg_proc p join pg_language l on l.oid = p.prolang
   where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prokind in ('f', 'p')
     and p.prorettype not in ('trigger'::regtype, 'event_trigger'::regtype)
     and has_function_privilege('authenticated', p.oid, 'execute')
     and not (p.proname = any (ajudantes)) and p.proname not like 'sou\_%'
     and not (p.proname = any (fecho))
     and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
     and not pg_temp.zzz399_protegida(p.oid);

  select array_agg(sig order by sig) into alheias from zzz399_alvos where not posso and lanname in ('plpgsql', 'sql');
  if alheias is not null then
    raise exception 'zzz399: sem permissão de dono para proteger: %', array_to_string(alheias, ', ');
  end if;

  -- dono de função protegida precisa executar a guarda (ela roda com os direitos dele)
  for r in select distinct pg_get_userbyid(p.proowner) as dono from zzz399_alvos a join pg_proc p on p.oid = a.oid
            where a.lanname in ('plpgsql', 'sql')
              and not has_function_privilege(p.proowner, 'public.exige_nao_parceira()'::regprocedure, 'execute') loop
    execute format('grant execute on function public.exige_nao_parceira() to %I', r.dono);
    raise notice 'zzz399: execute em exige_nao_parceira() para o dono %', r.dono;
    donos := donos || r.dono::text;
  end loop;

  -- 3) troca
  for r in select * from zzz399_alvos order by sig loop
    if r.lanname not in ('plpgsql', 'sql') then
      outras := outras || r.sig;
      continue;
    end if;
    def := pg_get_functiondef(r.oid);
    select p.prosrc into corpo from pg_proc p where p.oid = r.oid;
    -- a definição de hoje ainda compila? (se não, a função já está quebrada: pula)
    quebrada := false;
    begin
      execute def;
    exception when others then
      if sqlstate not in ('42P01', '42703', '42704', '42883', '42P13', '0A000', '42601') then
        raise exception 'zzz399: % falhou ao ser reexecutada (SQLSTATE %)', r.sig, sqlstate;
      end if;
      quebrada := true;
      quebradas := quebradas || format('%s (SQLSTATE %s)', r.sig, sqlstate);
    end;
    continue when quebrada;
    if r.atom then
      if position(E'\nBEGIN ATOMIC\n' in def) > 0 then
        novo := overlay(def placing E'\nBEGIN ATOMIC\n' || linha_atom from position(E'\nBEGIN ATOMIC\n' in def) for 14);
      elsif position(E'\nRETURN ' in def) > 0 then
        novo := overlay(def placing E'\nBEGIN ATOMIC\n' || linha_atom || ' ' from position(E'\nRETURN ' in def) for 1);
        novo := regexp_replace(novo, E'\n$', E';\nEND\n');
      else
        raise exception 'zzz399: não consegui proteger % (corpo padrão inesperado)', r.sig;
      end if;
    else
      -- cabeçalho = def menos o "AS $function$<prosrc>$function$\n" que pg_get_functiondef põe no fim
      dq := '$' || case when r.prokind = 'p' then 'procedure' else 'function' end;
      while position(dq in corpo) > 0 loop dq := dq || 'x'; end loop;
      dq := dq || '$';
      if right(def, length(dq || corpo || dq) + 4) <> 'AS ' || dq || corpo || dq || E'\n' then
        raise exception 'zzz399: não consegui proteger % (definição inesperada)', r.sig;
      end if;
      cab := left(def, length(def) - length(dq || corpo || dq) - 4);
      if r.lanname = 'plpgsql' then
        ini := pg_temp.zzz399_inicio(corpo);
        if ini is null then raise exception 'zzz399: não consegui proteger % (sem BEGIN)', r.sig; end if;
        corpo := left(corpo, ini - 1) || linha_plpgsql || substr(corpo, ini);
      else
        corpo := linha_sql || corpo;
      end if;
      tag := '$zzz399$';
      while position(tag in corpo) > 0 loop tag := '$zzz399' || md5(tag) || '$'; end loop;
      novo := cab || 'AS ' || tag || corpo || tag;
    end if;
    begin
      execute novo;
    exception when others then
      raise exception 'zzz399: não consegui proteger % (SQLSTATE %)', r.sig, sqlstate;
    end;
    -- confere a linha exata
    if not coalesce(pg_temp.zzz399_protegida(r.oid), false) then
      raise exception 'zzz399: não consegui proteger %', r.sig;
    end if;
    protegidas := protegidas || r.sig;
  end loop;

  raise notice 'zzz399: protegidas (%): %', cardinality(protegidas), coalesce(array_to_string(protegidas, ', '), '');
  if cardinality(quebradas) > 0 then
    raise notice 'zzz399: puladas, já quebradas (%): %', cardinality(quebradas), array_to_string(quebradas, ', ');
  end if;
  if cardinality(outras) > 0 then
    raise notice 'zzz399: linguagem sem guarda automática (%): %', cardinality(outras), array_to_string(outras, ', ');
  end if;
  perform set_config('zzz399.resultado', json_build_object(
    'protegidas', cardinality(protegidas), 'quebradas', cardinality(quebradas), 'fecho', cardinality(fecho),
    'donos_com_grant', cardinality(donos), 'outras_linguagens', cardinality(outras),
    'nomes_protegidas', protegidas, 'nomes_quebradas', quebradas,
    'nomes_fecho', (select coalesce(array_agg(x order by x), '{}') from unnest(fecho) x),
    'nomes_donos_com_grant', donos, 'nomes_outras_linguagens', outras)::text, true);
end $$;

commit;
